"""批量压缩 content/ 目录下的图片"""
import io
import os
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from PIL import Image, ImageOps, JpegImagePlugin

CONTENT_DIR = Path(sys.argv[1]) if len(sys.argv) > 1 else Path.cwd() / "content"
MIN_SIZE_KB = 50
MAX_WIDTH = 1200
WORKERS = 8
SUPPORTED_EXTENSIONS = {".png", ".jpg", ".jpeg"}
LANCZOS = getattr(getattr(Image, "Resampling", Image), "LANCZOS")


def _relative_label(filepath: Path, root: Path) -> str:
    try:
        return str(filepath.relative_to(root.parent))
    except ValueError:
        try:
            return str(filepath.relative_to(root))
        except ValueError:
            return filepath.name


def _atomic_write(filepath: Path, data: bytes) -> None:
    tmp_path = None
    try:
        with tempfile.NamedTemporaryFile(
            dir=filepath.parent,
            prefix=f".{filepath.stem}.",
            suffix=filepath.suffix,
            delete=False,
        ) as tmp:
            tmp_path = Path(tmp.name)
            tmp.write(data)
        os.replace(tmp_path, filepath)
    except Exception:
        if tmp_path is not None and tmp_path.exists():
            tmp_path.unlink(missing_ok=True)
        raise


def _prepare_jpeg(img: Image.Image) -> Image.Image:
    if img.mode in ("RGBA", "LA", "PA") or (
        img.mode == "P" and "transparency" in img.info
    ):
        rgba = img.convert("RGBA")
        bg = Image.new("RGB", rgba.size, (255, 255, 255))
        bg.paste(rgba, mask=rgba.getchannel("A"))
        return bg
    if img.mode not in ("RGB", "L"):
        return img.convert("RGB")
    return img


def compress_image(filepath: Path, root: Path) -> dict:
    size_before = filepath.stat().st_size
    size_kb_before = size_before / 1024
    rel_path = _relative_label(filepath, root)

    if size_kb_before < MIN_SIZE_KB:
        return {"status": "skip_small", "before": size_kb_before}

    try:
        out_bytes = None
        resized = False
        fmt = None

        with Image.open(filepath) as raw_img:
            if getattr(raw_img, "is_animated", False) or getattr(raw_img, "n_frames", 1) > 1:
                return {
                    "status": "skip_unchanged",
                    "before": size_kb_before,
                    "after": size_kb_before,
                    "saved": 0,
                    "path": rel_path,
                }

            fmt = raw_img.format
            if fmt not in ("PNG", "JPEG"):
                return {
                    "status": "skip_unchanged",
                    "before": size_kb_before,
                    "after": size_kb_before,
                    "saved": 0,
                    "path": rel_path,
                }

            icc_profile = raw_img.info.get("icc_profile")
            jpeg_subsampling = (
                JpegImagePlugin.get_sampling(raw_img) if fmt == "JPEG" else -1
            )

            img = ImageOps.exif_transpose(raw_img)
            img.load()

            exif_obj = img.getexif()
            exif_bytes = exif_obj.tobytes() if len(exif_obj) > 0 else None

            w, h = img.size
            if w > MAX_WIDTH:
                ratio = MAX_WIDTH / w
                new_h = max(1, int(h * ratio))
                img = img.resize((MAX_WIDTH, new_h), LANCZOS)
                resized = True

            save_kwargs = {"optimize": True}
            if icc_profile:
                save_kwargs["icc_profile"] = icc_profile
            if exif_bytes:
                save_kwargs["exif"] = exif_bytes

            if fmt == "PNG":
                buf_orig = io.BytesIO()
                img.save(buf_orig, format="PNG", **save_kwargs)
                best_buf = buf_orig

                if size_before > 200 * 1024 and img.mode in ("RGBA", "RGB"):
                    try:
                        method = (
                            Image.Quantize.FASTOCTREE
                            if img.mode == "RGBA"
                            else Image.Quantize.MEDIANCUT
                        )
                        img_q = img.quantize(colors=256, method=method)
                        buf_quant = io.BytesIO()
                        img_q.save(buf_quant, format="PNG", **save_kwargs)
                        if buf_quant.tell() < buf_orig.tell() * 0.7:
                            best_buf = buf_quant
                    except (ValueError, OSError) as q_err:
                        print(
                            f"  WARN: quantization skipped for {rel_path}: {q_err}",
                            file=sys.stderr,
                        )

                out_bytes = best_buf.getvalue()

            elif fmt == "JPEG":
                img = _prepare_jpeg(img)
                save_kwargs["quality"] = 85
                if jpeg_subsampling in (0, 1, 2) and img.mode == "RGB":
                    save_kwargs["subsampling"] = jpeg_subsampling
                buf = io.BytesIO()
                img.save(buf, format="JPEG", **save_kwargs)
                out_bytes = buf.getvalue()

        new_size = len(out_bytes)
        if fmt == "JPEG" and not resized:
            should_write = new_size < int(size_before * 0.95)
        else:
            should_write = new_size < size_before

        if should_write:
            _atomic_write(filepath, out_bytes)
            size_kb_after = new_size / 1024
            saved = size_kb_before - size_kb_after
            return {
                "status": "compressed",
                "before": size_kb_before,
                "after": size_kb_after,
                "saved": saved,
                "path": rel_path,
            }

        return {
            "status": "skip_unchanged",
            "before": size_kb_before,
            "after": size_kb_before,
            "saved": 0,
            "path": rel_path,
        }

    except Exception as e:
        return {
            "status": "error",
            "before": size_kb_before,
            "error": str(e),
            "path": str(filepath),
        }


def main() -> int:
    if not CONTENT_DIR.is_dir():
        print(f"ERROR: target directory does not exist: {CONTENT_DIR}", file=sys.stderr)
        return 1

    images = sorted(
        p
        for p in CONTENT_DIR.rglob("*")
        if p.is_file() and p.suffix.lower() in SUPPORTED_EXTENSIONS
    )

    stats = {
        "total": len(images),
        "skipped_small": 0,
        "skipped_unchanged": 0,
        "compressed": 0,
        "errors": 0,
        "saved_kb": 0.0,
    }
    print(f"Found {len(images)} images in {CONTENT_DIR}")

    total_before = 0.0
    total_after = 0.0

    with ThreadPoolExecutor(max_workers=WORKERS) as executor:
        futures = {executor.submit(compress_image, p, CONTENT_DIR): p for p in images}
        for future in as_completed(futures):
            result = future.result()
            status = result["status"]
            if status == "skip_small":
                stats["skipped_small"] += 1
                total_before += result["before"]
                total_after += result["before"]
            elif status == "skip_unchanged":
                stats["skipped_unchanged"] += 1
                total_before += result["before"]
                total_after += result["before"]
            elif status == "compressed":
                stats["compressed"] += 1
                total_before += result["before"]
                total_after += result["after"]
                stats["saved_kb"] += result["saved"]
                pct = (1 - result["after"] / result["before"]) * 100
                if result["saved"] > 50:
                    print(f"  -{result['saved']:.0f}KB ({pct:.0f}%) {result['path']}")
            else:
                stats["errors"] += 1
                print(
                    f"  ERROR: {result['error']} - {result.get('path', '?')}",
                    file=sys.stderr,
                )

    print(f"\n{'='*50}")
    print(f"Total:             {stats['total']} images")
    print(f"Skipped (small):   {stats['skipped_small']} (<{MIN_SIZE_KB}KB)")
    print(f"Skipped (no gain): {stats['skipped_unchanged']}")
    print(f"Compressed:        {stats['compressed']}")
    print(f"Errors:            {stats['errors']}")
    print(f"Before:            {total_before/1024:.1f} MB")
    print(f"After:             {total_after/1024:.1f} MB")
    if total_before > 0:
        print(
            f"Saved:             {stats['saved_kb']/1024:.1f} MB ({(1-total_after/total_before)*100:.1f}%)"
        )

    return 1 if stats["errors"] > 0 else 0


if __name__ == "__main__":
    raise SystemExit(main())
