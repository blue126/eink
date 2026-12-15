# eink｜BOOX Note Plus 有线墨水屏副屏

立项于 2026-12-14。**已验证 Mac 独立竖屏桌面、PDF 显示和断开后的窗口回收。NoteP 已完成原生分辨率 1404 × 1872 的 5 分钟视频测试。**

开发环境见 [BMAD 项目还原说明](_bmad/README.md)。

## 目标体验

一根 USB 数据线连接 Mac 和 Note Plus。Mac 创建独立的竖屏桌面，用户能将 calibre 或 PDF 窗口拖过去阅读，用手指点击、翻页、滚动。首次授权后，日常使用争取做到插线即连，无需 Wi-Fi、ADB 转发或手动运行补偿脚本。

## 使用 NoteP

按[构建与安装说明](poc/video/README.md)配套安装 NoteP.app 和 video.apk。运行 Mac 菜单栏应用，允许屏幕录制和辅助功能，接线后在菜单确认设备，并在 NoteP 允许 USB 配件。需要登录时自动启动可勾选“登录时打开”，再次点击关闭。日常连接无测试计时，自动识别普通 USB 和配件模式。

把文档拖到 NoteP USB 副屏。单指轻点选中文档，上下滑动滚动，左滑下一页，右滑上一页，按住半秒再移动拖动。翻页仅发给副屏触点下的焦点窗口。断线或睡眠后应用会重新等待连接，菜单提供状态、停止和重试入口。

手势和连接恢复需按[实机验证步骤](poc/video/README.md#验证)复核，尤其是关闭调试与 Wi-Fi 后的三轮插拔和唤醒。触控和自动恢复的代码已加入，以下勾选项记录实机验收进度。USB 排查保留 [M0 原型](poc/aoa/README.md)。

## 实机基线

| 项目 | 实测结果 |
|---|---|
| Mac | Apple Silicon，macOS 27.2.1，已有 Xcode 和 Homebrew libusb |
| 电子书 | BOOX Note Plus，代号 NoteP，RK3288，2 GB 内存，32 位 ARMv7 |
| 系统 | Android 6.0.1 / API 23，BOOX 3.3.2 构建 8706，已安装 Magisk 30.7 |
| 屏幕 | 竖屏 1404 × 1872，比例 3∶4。系统报告 20 Hz，墨水屏实际刷新表现待测 |
| 解码器 | 系统列出 OMX.rk.video_decoder.avc 和 OMX.rk.video_decoder.hevc，已实测 AVC，HEVC 待验证 |
| USB | Mac 充当主机并供电。AOA 2.0 握手后，设备从 2207:0011 切换到 18d1:2d01。接口 0 承载 AOA，接口 1 用于 ADB |

[M0 实测](poc/aoa/README.md)中，Mac 与平板均确认 **40/40 轮 SHA-256 校验通过**。测试帧长 127、1021、4093、8191、16381 字节，各 8 轮。每方向共 238,504 字节，Mac 从收到开场消息起计时 0.123 秒。该结果只验证短时通信，不能推断持续视频带宽、端到端延迟或充电速度。

普通 Android 应用通过系统 USB 配件授权即可收发。测试结束后已卸载测试应用，当时用 Root 恢复了 MTP + ADB。还要验证关闭 USB 调试后能否独立使用，以及正常拔插能否恢复。复测前在干净副本构建 APK。重新编译需要按 [build.sh](poc/aoa/build.sh) 的相对路径配置 JDK 17、Android 23 平台及 Build Tools 35.0.0。原测试签名私钥未复制。

## 技术选型

- **优先评估 [Spanly](https://github.com/caigenix/spanly)**。Mac 端已有[虚拟显示器](https://github.com/caigenix/spanly/blob/main/src/platform/mac/display.cpp)、[USB 配件传输](https://github.com/caigenix/spanly/blob/main/src/core/usb.cpp)和[公开协议](https://github.com/caigenix/spanly/blob/main/docs/PROTOCOL.md)，支持竖屏与触控。先核对现有客户端兼容性，必要时单独实现 API 23 接收端。桌面端采用 GPL-3.0-or-later，复用源码时注意分发义务。
- **备选参考 [Screenlet macOS](https://github.com/DavideLoconte/Screenlet-macos) 和 [Companion](https://github.com/DavideLoconte/Screenlet-companion)**。两端采用 MIT。现有 Android 工程要求 API 33 且限定横屏，适合参考解码和输入逻辑。
- **USB 基线**遵循 [Android Open Accessory](https://source.android.com/docs/core/interaction/accessories/aoa)。现有 Mac 程序只匹配本机测试过的产品编号。当前实现核对单台设备身份并避开 512 字节整数倍的 USB 写入。

## 建议验收顺序

- [x] M0 双向通信。两端校验全部通过，使用真实 USB 配件数据通道。
- [x] M1 连续视频。运行 5 分钟，文字可读、圆形比例正确、四角可见，延迟不持续增长。记录帧率、丢帧、CPU、内存和延迟。
- [x] M2 独立桌面。通过 ScreenCaptureKit 只捕获目标副屏，PDF 窗口可移入，竖屏铺满无拉伸，断开后窗口能找回。
- [ ] M3 触控。用有效画面区域归一化坐标，映射至 Mac 副屏逻辑坐标。验证四角、中心、拖动、翻页和滚动，覆盖 HiDPI 及多屏负坐标。
- [ ] M4 日常使用。测试冷启动、反复拔插和睡眠唤醒，验证无需 Root、ADB 或 Wi-Fi。静止时减少重复刷新，比较清晰度和残影。

## 之前的实测与取舍

spacedesk 的 Wi-Fi 横屏可用，强制竖屏后画面压缩，裁切补偿又造成触控错位。SlothMon 支持竖屏和触控，但浏览器回退到 MJPEG 后负载高、延迟明显，曾出现整机无响应，原因未确定，现已卸载。

HDMI 采集卡需要 NoteP 做 USB 主机。此前 RK818 空载短测未观察到升压达标。AOA 由 Mac 做主机，首版无需改电源寄存器、刷固件或拆屏。
