# Padbury Clock Revived

[English](README.md) | 简体中文

![macOS](https://img.shields.io/badge/macOS-13.0%2B-informational)
![Swift](https://img.shields.io/badge/language-Swift-orange)
![License](https://img.shields.io/github/license/Skeaner/Padbury-Clock-Revived)
![Latest Release](https://img.shields.io/github/v/release/Skeaner/Padbury-Clock-Revived)

<img src="screenshots/screenshot-0.png" width="100%">

一款极简风格的 macOS 原生时钟屏幕保护程序，Fork 自 [Kamik423/Padbury-Clock-Revived](https://github.com/Kamik423/Padbury-Clock-Revived)，最初灵感源自 [Robert Padbury](https://twitter.com/Padbury) 的经典作品 [Padbury Clock](https://padbury.app)。

本分支在原版优雅极简的基础上，新增了**仿 Fliqlo 圆角卡片背景**、**顶部日期与星期显示**、**防烧屏全屏光波效果**，并集成了 **GitHub Actions 一键构建与发布 Universal Binary `.saver`** 的工作流。

## 功能特性

- **仿 Fliqlo 圆角背景卡片**（可开关）：为时、分、秒分别显示圆角矩形卡片，并带经典翻页时钟中间细横分隔线；12 小时制下会在小时卡片左下角显示 `AM` / `PM` 标识。关闭后可随时切回原版极简纯数字样式。
- **顶部日期与星期显示**（可开关）：在时钟正上方无背景显示日期与星期，格式为 `yyyy-MM-dd EE`，星期自动跟随 macOS 系统语言（中文系统显示如 `2026-12-22 周二`，英文系统显示如 `2026-12-22 Tue`）。
- **防烧屏全屏波浪效果**（可开关 & 自定义间隔）：平时保持 1 FPS 超低功耗刷新，每隔设定时间（支持 `1 / 5 / 10 / 15 / 30 / 60 min`）自动以 60 FPS 从左向右扫过多道柔和正弦渐变光波，刷新全屏像素。光波配色自适应深色、浅色与夜间红光模式，并可在设置中点击 **Preview** 即时预览效果。
- **多种主题与夜间护眼模式**：支持深色（Dark）、浅色（Light）以及跟随系统外观（System）；开启夜间模式后，22:00 – 06:00 自动切换为低刺激红字显示。
- **丰富字体与字重**：内置 San Francisco、SF Mono、SF Rounded、New York 与 Neue Helvetica（原版风格），支持动态枚举并预览全部可用字重。
- **灵活定制**：支持 12/24 小时制、显示/隐藏秒数、冒号分隔符、自定义底部文字以及多显示器场景下的「仅主屏幕显示」。

<img src="screenshots/screenshot-1.png" width="32%"> <img src="screenshots/screenshot-2.png" width="32%"> <img src="screenshots/screenshot-3.png" width="32%">
<img src="screenshots/screenshot-4.png" width="32%"> <img src="screenshots/screenshot-5.png" width="32%"> <img src="screenshots/screenshot-6.png" width="32%">

## 安装方法

1. 前往 [Releases 页面](https://github.com/Skeaner/Padbury-Clock-Revived/releases) 或直接下载 [最新版本（`Padbury.Clock.Revived.saver.zip`）](https://github.com/Skeaner/Padbury-Clock-Revived/releases/latest/download/Padbury.Clock.Revived.saver.zip)。
2. 解压下载的压缩包，双击 `Padbury Clock Revived.saver` 完成安装。
3. 打开 **系统设置 -> 屏幕保护程序 -> Padbury Clock Revived**，点击 **选项…** 按需自定义各项配置。

> **macOS 安全提示说明**：由于 GitHub Actions 自动构建的社区版本采用 Ad-hoc 本地签名（未经付费 Apple Developer 账号公证），首次安装或打开时 macOS 可能会提示「无法验证开发者」。可通过以下任一方式放行：
> - 打开 **系统设置 -> 隐私与安全性**，在底部安全区域点击 **仍要打开**；或
> - 在终端中移除隔离属性后再双击安装：
>   ```bash
>   xattr -dr com.apple.quarantine "/你的路径/Padbury Clock Revived.saver"
>   ```

## 使用 GitHub Actions 一键打包发布

仓库内置了手动触发的发布工作流 [`.github/workflows/release.yml`](.github/workflows/release.yml)：

1. 进入 GitHub 仓库的 **Actions** 页面，选择 **Build and Release**。
2. 点击 **Run workflow**，输入版本号（例如 `1.3.0` 或 `v1.3.0`），可选填更新说明与是否为预发布版本。
3. 工作流将在 GitHub 托管的 macOS Runner（默认 `macos-15-intel`，可在运行页自由切换）上自动执行：
   - 使用 Xcode 构建 Apple Silicon + Intel 双架构 Universal Binary（`arm64` + `x86_64`）`.saver` 文件，并注入输入的版本号；
   - 执行 Ad-hoc 签名并打包为 `Padbury.Clock.Revived.saver.zip`；
   - 自动创建并推送对应 Git Tag（`v<版本号>`）；
   - 自动创建 GitHub Release 并上传可供 macOS 直接下载安装的 `.saver.zip`。

## 致谢

- 本项目 Fork 自 Hans Schülein 及各位贡献者维护的 [Kamik423/Padbury-Clock-Revived](https://github.com/Kamik423/Padbury-Clock-Revived)。
- 原始设计灵感来自 Robert Padbury 的 [Padbury Clock](https://padbury.app)。

## 更新日志

### 1.3.0

* 新增仿 Fliqlo 风格圆角背景卡片与中间翻页分隔线，支持在选项中开关
* 新增时钟顶部日期与星期显示（`yyyy-MM-dd EE`，无背景，星期自动跟随系统语言），支持在选项中开关
* 新增防烧屏全屏柔和光波扫屏功能，支持开关、显示间隔设置（`1`–`60 min`）以及即时预览按钮
* 使用纯 Swift 重构设置面板 UI，提升兼容性与可维护性
* 新增 GitHub Actions 手动输入版本号自动打 Tag 并发布 macOS `.saver` 的工作流
* 更新英文 `README.md` 并新增简体中文文档 `README_CN.md`

### 1.2.0 (2026-04-13)

* 新增可选底部自定义文字
* 适配 Apple Silicon 与新版 macOS
* 优化偏好设置持久化、多屏显示逻辑与低功耗重绘频率

### 更早版本

详见英文版 [README.md](README.md#changelog)。

## 开源协议

本项目基于 [MIT License](LICENSE.md) 开源。
