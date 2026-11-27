# AlaskaChinese's Blog

AlaskaChinese 的个人博客，基于 Hugo + Stack 主题定制构建，采用 `main` 分支纯源码维护并由 GitHub Actions 自动构建部署至 GitHub Pages。

* **线上博客地址**：[https://alaskachinese.github.io/](https://alaskachinese.github.io/)
* **静态框架**：[Hugo Extended](https://gohugo.io/)（推荐版本：`v0.169.0`）
* **博客主题**：[hugo-theme-stack](https://github.com/CaiJimmy/hugo-theme-stack)（v4.0.3 Submodule）
* **在线后台**：`/admin/`（基于 Sveltia CMS + GitHub OAuth）

---

## ✨ 核心特性

- 🎨 **极简现代视觉**：卡片大圆角、优雅标签、macOS 风格代码高亮窗口头与一键代码复制。
- 🌈 **个性化横幅**：首页欢迎动态横幅（`Welcome back to AlaskaChinese's Blog ！` 字符跳动特效）。
- 🌓 **深浅色模式自适应**：默认根据访客系统偏好智能切换深色/浅色模式，并支持侧边栏手动切换与 Giscus / RSS 样式同步。
- ⏳ **实时运行时间看板**：页脚动态时钟从 **2026-11-09** 开始实时显示站点运行天数与时分秒。
- 💬 **Giscus (GitHub Discussions) 评论系统**：支持访客使用 GitHub 账号登录留言交流、表情互动与回复。
- 📄 **全功能独立页面**：
  - 📚 **归档 (`/archives/`)**：按年份与月份梳理历史博文。
  - 🔍 **搜索 (`/search/`)**：站内全文即时搜索。
  - 🔗 **友链 (`/links/`)**：友情链接展示卡片。
  - 💬 **留言 (`/talk/`)**：专属讨论与交流留言板。
  - 👤 **关于 (`/about/`)**：博主个人介绍。

---

## 🛠️ 本地环境初始化

1. **安装 Hugo Extended (`v0.169.0`)**  
   请确保安装 **Hugo Extended**（包含 LibSass 支持）。注意 Hugo `v0.170.0+` 移除了内置 LibSass，当前工作流与本地构建统一固定为 `v0.169.0`。

2. **拉取仓库与主题子模块**  
   ```powershell
   git clone --recursive https://github.com/AlaskaChinese/AlaskaChinese.github.io.git
   # 如果已克隆但 themes/hugo-theme-stack 为空：
   git submodule update --init --recursive
   ```

---

## 🚀 写作与自动部署流程

本仓库采用 **GitHub Actions 自动构建部署（`GitHub Actions` 作为 Pages 发布源）**：`main` 分支只保留源码、内容与静态资源，**无需**将编译生成的 HTML/CSS/JS 提交到根目录。

### 1. 新建文章（使用一键脚本）

在 PowerShell 中执行：

```powershell
.\new-post.ps1 -Title "你的文章标题" -Slug "article-slug" -Category "系统美化" -Tags "Windows,技巧" -Push
```

脚本会在 `content/post/article-slug/index.md` 生成标准 Frontmatter 模板；传入 `-Push` 或在确认提示时输入 `y`，脚本将自动执行本地 Hugo 校验（若已安装 Hugo）、提交文章目录、`git pull --rebase` 并推送到 `main`，由 GitHub Actions 自动上线。

### 2. 本地实时预览（含草稿）

```powershell
hugo server -D
```

浏览器访问 `http://localhost:1313/` 即可边写边实时预览。

### 3. 修改已有内容与图片压缩

- **修改文章或页面**：直接编辑 `content/` 下对应的 `.md` 文件（或通过 `/admin/` 在线编辑），提交并 `git push origin main` 即可自动触发部署。
- **本地压缩图片（可选）**：
  ```powershell
  pip install Pillow
  python scripts/compress-images.py
  ```
  CI 构建流程在打包前也会自动运行图片压缩脚本对当次构建产物进行优化。

---

## 📁 目录架构

```text
AlaskaChinese.github.io/
├── .github/workflows/deploy.yaml  # GitHub Actions 自动压缩、Hugo 编译与 Pages 部署工作流
├── archetypes/                     # 文章与分类/标签新建模板
├── assets/
│   ├── icons/                     # 自定义覆写的 Tabler SVG 图标
│   ├── img/                       # 头像与 Favicon
│   └── scss/custom.scss           # 主题自定义样式表
├── content/
│   ├── post/                      # 博客文章 Page Bundle 目录
│   ├── categories/                # 分类本地化与自定义元信息
│   ├── tags/                      # 标签本地化索引
│   └── page/                      # 归档、搜索、友链、留言、关于等独立页面
├── layouts/                       # 首页欢迎横幅、侧边栏、页脚、RSS 等自定义模板
├── scripts/
│   └── compress-images.py         # 图片自动压缩优化脚本
├── static/
│   ├── admin/                     # Sveltia CMS 在线管理后台配置与入口
│   ├── .nojekyll                  # 禁用 Jekyll 处理
│   ├── code-header.svg            # macOS 代码块窗口头图标
│   ├── robots.txt                 # 搜索引擎爬虫与 Sitemap 声明
│   └── rss-style.xsl              # RSS 订阅源 XSLT 美化样式表
├── themes/hugo-theme-stack/       # Stack 主题 Submodule (v4.0.3)
├── hugo.yaml                      # Hugo 全局核心配置文件
├── new-post.ps1                   # 本地一键新建与推送文章脚本
└── README.md
```
