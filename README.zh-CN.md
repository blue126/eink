# eink：把 BOOX Note Plus 变成 Mac 的有线墨水屏副屏

[English](README.md)

一根 USB 线，把旧的 **BOOX Note Plus** 墨水屏平板变成 Mac 的竖屏副屏。把 PDF 或 calibre 窗口拖过去，用手指点击、滚动和翻页。日常使用不需要 Wi-Fi、ADB 或 Root。

Mac 新建一块独立的 702 × 936 点（1404 × 1872 像素）虚拟屏，用 ScreenCaptureKit 采集，编码成 H.264，通过 USB 配件协议（AOA）发给平板。平板用硬件解码器显示，并把原始触点发回 Mac，由 Mac 转成点击、滚动、翻页和拖动。

## 当前状态

可以日常使用。在作者的平板和 Mac 上实测：

- 登录后自动启动菜单栏应用，只运行一个实例，重启后授权保留。
- 拔线重插、Mac 睡眠唤醒，以及**关闭** USB 调试和 Wi-Fi 后的三次拔插，都能自动恢复，无需手动操作。
- 在 PDF 阅读器和 calibre 中单指点击、滚动、翻页和长按拖动。

## 工作原理

```mermaid
flowchart LR
  subgraph Mac
    App["菜单栏应用<br/>管理连接"] -->|每次连接一个进程| Helper["video daily<br/>虚拟屏 · 采集 · H.264 · 输入"]
  end
  subgraph Tablet["BOOX Note Plus"]
    Recv["NoteP Video<br/>MediaCodec 解码 · 触控"]
  end
  Helper -->|"USB AOA：视频帧、光标"| Recv
  Recv -->|"原始触点、帧回执"| Helper
```

- **Mac 做决定，平板只上报。** 手势识别、目标窗口检查和发帧节奏都在 Mac 上，平板只负责显示和上报触点。
- **每次连接一个进程。** 常驻的菜单栏应用为每次连接启动一个新的连接进程，进程退出后按退避策略重试。
- **照顾墨水屏。** 画面不变时不重复发帧，也从不强制全刷。

设计细节见[架构骨架](_bmad-output/planning-artifacts/architecture/architecture-eink-2026-12-15/ARCHITECTURE-SPINE.md)（英文）和[架构讲解](_bmad-output/planning-artifacts/architecture/architecture-eink-2026-12-15/ARCHITECTURE-EXPLAINER.md)（中文）。

## 环境要求

| | 已测试 |
|---|---|
| 平板 | BOOX Note Plus（RK3288，32 位 ARMv7），Android 6.0.1 / API 23，BOOX 固件 3.3.2 |
| Mac | Apple Silicon，macOS 27.2.1 |
| 线材 | USB 数据线；Mac 做 USB 主机并给平板供电 |
| 构建工具 | Xcode 命令行工具、Homebrew `libusb`、JDK 17、Android SDK Platform 23 和 Build Tools 35.0.0，安装 APK 需要 `adb` |
| 签名 | 钥匙串中的 Apple Development 证书（在 Xcode 里用 Apple ID 免费获取） |

其他 BOOX 型号和 Android 版本未测试。平板需要支持 USB 配件模式。

## 构建与安装

先用 Android Studio 的 SDK Manager 或 `sdkmanager "platforms;android-23" "build-tools;35.0.0"` 把 Platform 23 和 Build Tools 35.0.0 安装到 `~/Library/Android/sdk`，然后在仓库根目录运行：

```sh
brew install libusb openjdk@17
brew install --cask android-platform-tools
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
export ANDROID_JAR="$HOME/Library/Android/sdk/platforms/android-23/android.jar"
export BUILD_TOOLS="$HOME/Library/Android/sdk/build-tools/35.0.0"
export OUT="$HOME/.notep-build"
umask 077
bash poc/video/tests/run.sh
bash poc/video/build.sh
```

构建产物 `NoteP.app` 和 `video.apk` 输出到 `$OUT`。钥匙串里有多个代码签名证书时，先把 `NOTEP_SIGN_IDENTITY` 设为目标证书的 SHA-1。

1. 把 `$OUT/NoteP.app` 复制到 `~/Applications/` 并打开。在菜单中选择 **请求屏幕录制和设备控制权限…**，允许屏幕录制和辅助功能，然后退出并重新打开 NoteP。
2. 在平板上打开 USB 调试并接上数据线，在平板上允许调试授权，再运行 `adb install -r $OUT/video.apk`。
3. 在菜单中选择 **信任 NoteP …**，并在平板上允许 USB 配件。
4. 可选：在菜单中打开 **登录时打开**。之后可以关闭 USB 调试。

**请保管好 APK 签名密钥。** 首次构建时 `build.sh` 会生成 `$OUT/video.p12`，换了密钥签名的 APK 无法覆盖安装已有应用。请把它备份到仓库外。构建、签名和诊断细节见 [poc/video/README.md](poc/video/README.md)。

## 使用方法

把文档窗口拖到 NoteP 副屏上。

| 手势 | 作用 |
|---|---|
| 轻点 | 点击并选中窗口 |
| 上下滑动 | 滚动 |
| 左滑 / 右滑 | 下一页 / 上一页 |
| 按住半秒后移动 | 拖动；在文字上按词选择 |

翻页只发给 NoteP 副屏上手指下方、已获得焦点的窗口。菜单显示连接状态，并提供停止、重试和退出。

## 已知限制

- 仅在一台 BOOX Note Plus 和一台 Mac 上测试过。
- 用到 macOS 私有接口 `CGVirtualDisplay` 和文石未公开的刷新接口，系统或固件升级后可能失效。
- Mac 睡眠时拔线，曾出现一次平板整机重启，插回后自动恢复，原因未明。
- NoteP 运行时把平板切到 MTP，Mac 会把它切回视频模式。
- 开着 USB 调试时，每次切换 USB 模式要等平板 USB 初始化约 10 秒。
- `Info.plist` 写的最低系统是 macOS 13.0，实际构建产物要求构建机的 macOS 版本。
- 小字边缘与墨水屏原生显示相比可能有轻微毛刺。

## 目录结构

| 路径 | 内容 |
|---|---|
| `poc/video/` | 主程序：Mac 端和菜单栏应用（`*.m`、`*.h`）、Android 接收端（`*.java`）、测试和构建脚本 |
| `poc/aoa/` | M0 AOA 回声原型，作为 USB 传输基线保留 |
| `_bmad-output/` | 规格、验收记录、架构和调研，用 [BMAD Method](https://github.com/bmad-code-org/BMAD-METHOD) 编写 |
| `_bmad/`、`.claude/`、`.agent/`、`AGENTS.md` | 开发本项目时使用的 AI 代理配置 |

## 致谢

虚拟屏思路参考了 [Spanly](https://github.com/caigenix/spanly)（GPL-3.0），并借用了其公开协议中的部分消息帧格式，未包含 Spanly 的代码。[Screenlet](https://github.com/DavideLoconte/Screenlet-macos)（MIT）作为参考。

## 免责声明

这是个人业余项目，与文石（Onyx International / BOOX）和 Apple 无关，也未获其认可。项目依赖私有和未公开的接口，使用风险自负。

## 许可证

[Apache License 2.0](LICENSE)。`_bmad/` 下随附的 BMAD 文件保留其 [MIT 许可证](_bmad/LICENSE)。Mac 端连接进程静态链接 [libusb](https://github.com/libusb/libusb)（LGPL-2.1-or-later），如分发构建好的 `NoteP.app`，请遵守 libusb 的许可条款。
