# M1 · NoteP 有线视频测试

这套原型用 Mac 生成测试图，经过 VideoToolbox、USB 配件通道和 NoteP 的 MediaCodec，显示到竖屏 SurfaceView。测试图的帧号每帧递增，黑点每 10 秒转一圈。四角标记用来检查裁切，圆形用来检查比例，三行文字用来比较可读性。

## 构建

Mac 需要 Xcode、Homebrew libusb、JDK 17、Android SDK Platform 23 和 Build Tools 35.0.0。真机安装和采集日志需要 adb。以下命令从仓库根目录运行。

```sh
export JAVA_HOME=$(/usr/libexec/java_home -v 17)
export ANDROID_JAR="$HOME/Library/Android/sdk/platforms/android-23/android.jar"
export BUILD_TOOLS="$HOME/Library/Android/sdk/build-tools/35.0.0"
export OUT=/private/tmp/eink-m1
bash poc/video/build.sh
```

也可将解压后的工具放在 `$OUT` 下，使用默认的 `jdk/Contents/Home`、`android-6.0/android.jar` 和 `android-15/`。构建脚本在输出目录生成 Mac 程序、APK、临时编译目录和调试签名 `video.p12`。更新已安装的 APK 需要保留相同签名。

## 运行

只连接一台目标设备。首次从 MTP 模式开始，在平板上允许 NoteP Video 使用 USB 配件。

```sh
cd "$OUT"
adb -d install -r video.apk
adb -d shell am start -n local.notep.video/.Main
./video start 300 768
```

若平板已经处于配件模式，包括刚完成 M0 复测的情况，用 `listen` 代替 `start`。若 M0 测试应用仍占用配件接口，先执行 `adb -d shell am force-stop local.notep.aoacheck`。每次结束后轻点 NoteP Video 的结果页重新连接，再启动下一轮。

```sh
./video listen 5 960
./video listen 5 1404
```

第二个参数是秒数，最后一个参数是宽度，默认 768。所有档位采用 3∶4、10 fps、H.264 Baseline、无 B 帧。在 Mac 上可以离线检查编码器，命令会在当前目录写入并覆盖 `sample.h264`。裸流不包含可靠的播放时钟，帧率以实时运行统计为准。

```sh
./video file 3 768
ffprobe -v error -count_frames -show_entries stream=width,height,profile,has_b_frames,nb_read_frames sample.h264
```

## 观察和诊断

- 用 `/usr/bin/time -l ./video listen 300` 记录 Mac CPU 时间和峰值 RSS。用 `adb -d logcat -s NotePVideo:I` 查看解码器、输出尺寸及提交进度，`adb -d shell dumpsys meminfo local.notep.video` 查看接收端内存。视频和回执走 USB 配件接口，ADB 用于安装和观察。
- 主机每 100 帧报告一次累计值。中间的 `ack` 是最近确认的帧号，报告时刚发送的帧通常还在路上。结束时 `decoded` 是实际收到的回执数。比较 `sent` 与 `decoded` 判断有多少已发帧未确认。`skipped` 是因积压或错过时限而未编码的时隙数。
- `mean` 和 `peak` 从主机开始绘图计时，直到收到接收端调用 `releaseOutputBuffer(index,true)` 后的回执。它包括编码、传输、解码提交和回程。要测量墨水屏刷新到肉眼可见的延迟，需要用相机同时拍摄时间基准和屏幕。
- 若传输意外中止，退出应用再重新打开，必要时拔插数据线并用 `start`。本原型没有自动重连。

## 协议选择

[Spanly 桌面端](https://github.com/caigenix/spanly)支持虚拟屏和触控，M2 已参考其虚拟屏方案。[安装说明](https://github.com/caigenix/spanly/blob/main/docs/install.md)要求设备端另装客户端，尚未验证该客户端对 Android 6、ARMv7 的支持。M1 使用独立的 API 23 接收端，便于固定分辨率、观测解码器和逐帧计时。

消息沿用 [Spanly 公开协议](https://github.com/caigenix/spanly/blob/main/docs/PROTOCOL.md)中的大端头和 HELLO、SIZE、CONFIG、FRAME、ACK、STREAM_STOP。配件标识、握手范围和支持的尺寸限定在本实验，两端应配套使用。未实现完整的 Spanly 配对和控制流程。

每个 USB 写入最多 16383 字节，避开 512 的整数倍。接收端用 16 KiB 缓冲区和消息长度重组，单帧上限 1 MiB。Android 6 的配件文件描述符拒绝 FIONREAD，因此读取器避免查询底层可读字节数。主机最多保留 4 帧未确认，积压时跳过新的采样时隙。每秒至少一个关键帧，存在两帧未确认时强制发关键帧，给后续帧留一个空位。接收端检测到帧号不连续时等待关键帧恢复。

## 2026-12-14 实测

M0 复测 40/40 通过，耗时 0.149 秒。M1 在 NoteP 上使用 OMX.rk.video_decoder.avc。USB 控制器 ff580000.usb 的 current_speed、maximum_speed 均为 high-speed，Mac 的 UsbLinkSpeed 为 480000000，bcdUSB 为 0x0200。与 [RK3288 数据表第 23 页](https://opensource.rock-chips.com/images/4/49/Rockchip_RK3288_Datasheet_V2.7-20191227.pdf#page=23) 的 USB OTG 2.0 一致。

| 尺寸 | 时长 | 帧统计 | 跳过时隙 | 平均 / 峰值回执时间 |
|---|---|---|---|---|
| 768 × 1024 | 主机运行 288.84 秒，手动停止 | 最后完整采样已发 2800，确认至 2799 | 2 | 38.5 / 267.9 ms |
| 960 × 1280 | 5 秒 | 49/49 回执 | 1 | 41.1 / 293.0 ms |
| 1404 × 1872 | 5 秒 | 48/48 回执 | 2 | 53.7 / 416.4 ms |
| 1404 × 1872，恢复逻辑修订后 | 8 秒 | 77/77 回执 | 3 | 57.2 / 453.0 ms |

首轮截图中四角和圆形完整。第 300 帧和第 2800 帧累计平均耗时分别为 38.4 和 38.5 ms。Mac 进程 CPU 时间 6.00 秒，峰值 RSS 39.7 MiB。平板 9 次采样跨度 242 秒，应用 PSS 12524–12532 KiB，应用进程 CPU 时间占整机总 CPU 时间约 0.92%（按 /proc/stat 和进程 stat 差值计算，不含媒体服务）。测试提前结束，未收集最后一批回执。最后一轮 1404 × 1872 短测时，用户观察到画面比上一轮更清晰，残影明显减少。上一轮为 768 × 1024 丢帧恢复测试，两轮播放条件不同。残影差异的原因待确认。

单独用临时发送端跳过第 5 帧，原先在第 8 帧补发关键帧时发送窗口用尽，回执超时。改为第 7 帧补发关键帧，允许第 8 帧继续入队。复测收到第 7 帧及后续回执，直到第 29 帧结束。正常构建不注入丢帧。

### 原生分辨率 5 分钟验收

1404 × 1872，10 fps，300 秒。3000 个时隙中主机跳过 21 个，其余 2979 帧全部收到回执，实际 9.93 fps。第 100 帧累计平均 55.6 ms，结束时 55.2 ms，峰值 548.4 ms。期间另行创建、移除了三次虚拟屏，跳过时隙集中在启动和显示器配置变化期间。

Mac 发送端 CPU 时间 10.97 秒，峰值 RSS 46.3 MiB。平板 10 次采样覆盖约 264 秒，应用 PSS 11099–11566 KiB，应用进程 CPU 时间占整机约 0.96%，媒体服务约 0.72%。

## M2 · Mac 扩展桌面

构建命令与 M1 相同。Mac 端需要屏幕录制权限。先用 `./video probe` 创建独立虚拟屏并读取第一帧，进程退出时移除屏幕。此命令不使用 USB。随后打开平板上的 NoteP Video，已处于配件模式时轻点结果页，运行以下命令试用 60 秒。

```sh
cd "$OUT"
./video listen 60 desktop
```

若从普通 MTP 模式开始，改用 `./video start 60 desktop`。看到 `NoteP capture ready` 后，按终端报告的屏幕位置拖入文档窗口。例如 `at -702,0` 表示从主屏左边缘拖出。计时结束后 macOS 会移除虚拟屏，平板显示解码统计。若提前中断导致平板停在最后一帧，重新打开接收端。

- 虚拟屏使用 macOS 的非公开 CGVirtualDisplay 接口，系统更新后需重新验证。实现参考了 [Spanly 的虚拟屏方案](https://github.com/caigenix/spanly/blob/main/src/platform/mac/display.cpp)，在本项目中用 Objective-C 实现。
- Mac 桌面为 702 × 936 逻辑点，HiDPI 输出 1404 × 1872。启动时检查目标是独立副屏，按新建屏幕的 ID 选择 ScreenCaptureKit 过滤器。若屏幕进入镜像、变成主屏或消失，发送端中止。
- 采集流关闭音频，仅保留最新完整画面。编码端按 10 fps 采样，静止时仍会重复发送。画面支持鼠标指针，触控回传属于 M3。

### 2026-12-14 实机结果

副屏位于主屏左侧，原点 (-702, 0)。独立 macOS 窗口测试 18 秒，179/179 帧确认，平均 50.3 ms。另用 PDFKit 生成并显示单页 PDF，程序将文档窗口从主屏移动到副屏，10 秒内 98/98 帧确认，平均 50.5 ms。平板截图确认竖屏文档完整。两次发送进程退出后，在线显示器列表均恢复原状，测试窗口回到主屏 (120, 100)。这里验证了进程正常退出，物理拔线恢复和触控仍待验证。
