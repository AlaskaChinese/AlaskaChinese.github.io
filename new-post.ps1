<#
.SYNOPSIS
    AlaskaChinese Hugo 博客一键新建与发布脚本 (Mode A: 纯源码 + GitHub Actions 自动部署)
.DESCRIPTION
    用于创建 Hugo 文章 Page Bundle 目录和 index.md 模板，并可选通过 Git 推送至 GitHub 触发 Actions 自动编译上线。
.EXAMPLE
    .\new-post.ps1 -Title "新文章" -Slug "my-article" -Category "系统美化" -Tags "Windows,技巧" -Push
#>

param(
    [string]$Title,
    [string]$Slug,
    [string]$Category = "系统美化",
    [string]$Tags = "Windows,技巧",
    [string]$Description = "",
    [switch]$Push,
    [switch]$Draft
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Format-YamlString {
    param([AllowEmptyString()][string]$Value)
    if ($null -eq $Value) { $Value = "" }
    $escaped = $Value.Replace('\', '\\').Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n').Replace("`t", '\t')
    return '"' + $escaped + '"'
}

function Format-YamlStringList {
    param([AllowEmptyString()][string]$RawList)
    if ([string]::IsNullOrWhiteSpace($RawList)) {
        return "[]"
    }
    $items = @($RawList -split '[,，]' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" } | ForEach-Object { Format-YamlString $_ })
    if ($items.Count -eq 0) {
        return "[]"
    }
    return "[" + ($items -join ", ") + "]"
}

function Test-SafeSlug {
    param([string]$Candidate)
    if ([string]::IsNullOrWhiteSpace($Candidate)) { return $false }
    if ($Candidate.Contains("/") -or $Candidate.Contains("\") -or $Candidate.Contains("..")) { return $false }
    if ($Candidate -match '^(?i)(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$') { return $false }
    return ($Candidate -match '^[a-z0-9]+(?:[-_][a-z0-9]+)*$')
}

function Find-HugoExecutable {
    $cmd = Get-Command hugo -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $localFallback = "D:\Programs\Hugo\hugo.exe"
    if (Test-Path $localFallback) { return $localFallback }
    return $null
}

function Invoke-GitChecked {
    param(
        [string[]]$GitArgs,
        [string]$FailureMessage
    )
    & git @GitArgs
    if ($LASTEXITCODE -ne 0) {
        throw "$FailureMessage (exit code: $LASTEXITCODE)"
    }
}

$repoRoot = $PSScriptRoot
if (-not (Test-Path (Join-Path $repoRoot "hugo.yaml")) -or -not (Test-Path (Join-Path $repoRoot ".git"))) {
    Write-Host "错误：请在博客仓库根目录下运行 new-post.ps1 ($repoRoot)。" -ForegroundColor Red
    exit 1
}

Push-Location $repoRoot
try {
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "   AlaskaChinese Hugo 博客一键新建工具   " -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan

    if ([string]::IsNullOrWhiteSpace($Title)) {
        $Title = Read-Host "请输入文章标题"
    }
    $Title = $Title.Trim()
    if ([string]::IsNullOrWhiteSpace($Title)) {
        Write-Host "文章标题不能为空！" -ForegroundColor Red
        exit 1
    }

    if ([string]::IsNullOrWhiteSpace($Slug)) {
        $asciiPart = ($Title -replace '[^a-zA-Z0-9\s-]', '' -replace '\s+', '-' -replace '-{2,}', '-').Trim('-').ToLowerInvariant()
        if ($asciiPart) {
            $defaultSlug = "$(Get-Date -Format 'yyyy-MM-dd')-$asciiPart"
        } else {
            $defaultSlug = "post-$(Get-Date -Format 'yyyyMMdd-HHmm')"
        }
        $inputSlug = Read-Host "请输入文章 Slug (仅支持小写字母/数字/连字符, 默认: $defaultSlug)"
        if ([string]::IsNullOrWhiteSpace($inputSlug)) {
            $Slug = $defaultSlug
        } else {
            $Slug = $inputSlug.Trim()
        }
    }

    $Slug = $Slug.Trim().ToLowerInvariant()
    if (-not (Test-SafeSlug $Slug)) {
        Write-Host "非法的 Slug：'$Slug'。仅允许小写字母、数字、连字符(-)和下划线(_)，且不能包含路径分隔符或 '..'。" -ForegroundColor Red
        exit 1
    }

    $postRoot = [System.IO.Path]::GetFullPath((Join-Path $repoRoot "content\post"))
    $postDir = [System.IO.Path]::GetFullPath((Join-Path $postRoot $Slug))
    if (-not $postDir.StartsWith($postRoot + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
        Write-Host "路径校验失败：Slug 超出 content\post 目录。" -ForegroundColor Red
        exit 1
    }

    if (-not (Test-Path $postDir)) {
        New-Item -ItemType Directory -Path $postDir -Force | Out-Null
    }

    $postFile = Join-Path $postDir "index.md"
    if (Test-Path $postFile) {
        Write-Host "文章文件 content\post\$Slug\index.md 已存在，将保留原内容。" -ForegroundColor Yellow
    } else {
        $dateStr = Get-Date -Format "yyyy-MM-ddTHH:mm:sszzz"
        $yamlTitle = Format-YamlString $Title
        $yamlDesc = Format-YamlString $Description
        $yamlSlug = Format-YamlString $Slug
        $yamlCategories = Format-YamlStringList $Category
        $yamlTags = Format-YamlStringList $Tags
        $draftStr = if ($Draft) { "true" } else { "false" }

        $template = @"
---
title: $yamlTitle
description: $yamlDesc
date: $dateStr
slug: $yamlSlug
image: ""
math: false
license: ""
draft: $draftStr
build:
  list: always
categories: $yamlCategories
tags: $yamlTags
---

## 前言

在此开始撰写文章内容...

## 正文

### 小节标题

正文详情...

## 总结
"@
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($postFile, $template + "`n", $utf8NoBom)
        Write-Host "已创建文章：content\post\$Slug\index.md" -ForegroundColor Green
    }

    $shouldPush = $Push.IsPresent
    if (-not $shouldPush) {
        $answer = (Read-Host "是否立即提交并推送到 GitHub 触发自动部署? (y/n)").Trim()
        $shouldPush = ($answer -eq 'y' -or $answer -eq 'Y')
    }

    if ($shouldPush) {
        $themeCheck = Join-Path $repoRoot "themes\hugo-theme-stack\theme.toml"
        if (-not (Test-Path $themeCheck)) {
            Write-Host "警告：themes\hugo-theme-stack 子模块未初始化，跳过本地 Hugo 预校验。如需本地预览请先运行: git submodule update --init --recursive" -ForegroundColor Yellow
        } else {
            $hugoExe = Find-HugoExecutable
            if ($hugoExe) {
                $tempBuildDir = Join-Path ([System.IO.Path]::GetTempPath()) ("hugo-verify-" + [System.Guid]::NewGuid().ToString("N"))
                try {
                    Write-Host "正在使用 Hugo 执行预编译校验..." -ForegroundColor Cyan
                    & $hugoExe --source $repoRoot --destination $tempBuildDir --quiet
                    if ($LASTEXITCODE -ne 0) {
                        throw "Hugo 预编译校验失败，已中止推送 (exit code: $LASTEXITCODE)"
                    }
                } finally {
                    if (Test-Path $tempBuildDir) {
                        Remove-Item -Path $tempBuildDir -Recurse -Force -ErrorAction SilentlyContinue
                    }
                }
            } else {
                Write-Host "提示：未检测到本地 Hugo 可执行文件，跳过本地预编译校验（将由 GitHub Actions 自动编译）。" -ForegroundColor Yellow
            }
        }

        $branch = (& git rev-parse --abbrev-ref HEAD).Trim()
        if ($LASTEXITCODE -ne 0 -or $branch -ne "main") {
            throw "当前不在 main 分支 (当前: '$branch')，已中止推送。"
        }

        $postRelDir = "content/post/$Slug"
        Invoke-GitChecked @("add", "--", $postRelDir) "git add 失败"

        & git diff --cached --quiet -- $postRelDir
        $diffCode = $LASTEXITCODE
        if ($diffCode -eq 1) {
            Invoke-GitChecked @("commit", "-m", "feat(post): publish $Title") "git commit 失败"
        } elseif ($diffCode -eq 0) {
            Write-Host "提示：$postRelDir 没有新增或修改内容需要提交，直接检查远程同步与推送。" -ForegroundColor Yellow
        } else {
            throw "git diff --cached 检查失败 (exit code: $diffCode)"
        }

        Invoke-GitChecked @("pull", "--rebase", "--autostash", "origin", "main") "git pull --rebase 失败"
        Invoke-GitChecked @("push", "origin", "main") "git push 失败"

        Write-Host "🎉 已成功推送到 GitHub！GitHub Actions 将自动完成编译与部署。" -ForegroundColor Green
    } else {
        Write-Host "文章已在本地保存（content\post\$Slug\index.md）。编辑完毕后执行 git add / git commit / git push origin main 即可触发自动上线。" -ForegroundColor Yellow
    }
} finally {
    Pop-Location
}
