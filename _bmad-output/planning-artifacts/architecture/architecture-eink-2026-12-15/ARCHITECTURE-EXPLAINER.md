---
title: 'NoteP 有线副屏架构讲解 / Architecture explainer'
companion: ARCHITECTURE-SPINE.md
created: '2026-12-15'
---

# NoteP 有线副屏是怎么工作的

一根 USB 线把 BOOX Note Plus 变成 Mac 的竖屏副屏：Mac 把一块独立虚拟屏编码成视频发给平板，平板把手指触点发回 Mac，由 Mac 变成点击、滚动和翻页。约束清单见 [ARCHITECTURE-SPINE.md](ARCHITECTURE-SPINE.md)，本文解释它们为什么成立。

## 一、整体分工 / Who does what

```mermaid
flowchart LR
  subgraph Mac["Mac：大脑"]
    App["菜单栏应用 app.m<br/>常驻，负责启动、重试、信任、登录项"]
    Helper["连接进程 video daily<br/>host.m：USB 和编码<br/>desktop.m：虚拟屏、采集、模拟输入"]
    App -- "每次连接启动一个" --> Helper
    Helper -- "stdout 状态行 + 退出码" --> App
  end
  subgraph Tablet["NoteP：薄终端"]
    Main["NoteP Video<br/>Main.java：USB、解码、显示"]
  end
  Helper -- "H.264 视频、光标位置" --> Main
  Main -- "原始触点、帧回执、存活" --> Helper
```

**Mac 做决定，平板只显示和上报（AD-1）。** 判断一次触摸是点击、滚动、翻页还是拖动，全在 Mac 的 `touch.h`。平板只上报按下、移动、抬起和长按，并在多指、画面外、失去焦点或尺寸变化时取消。这样调整手势只需重装 Mac 端；代价是每次触摸都要过一次 USB。

**菜单栏应用不碰 USB（AD-2）。** 每次连接都起一个新的 `video daily` 子进程，连接一断它就退出，退出码说明原因（如身份不符、需要确认信任、平板未授权）。没接设备时它会一直等待，不会退出。菜单栏应用读退出码决定显示什么、多久后重试。好处是任何异常都随进程一起清理干净，不会出现两个虚拟屏或卡住的状态。

## 二、一次连接的过程 / One session

```mermaid
sequenceDiagram
  participant App as 菜单栏应用
  participant H as video daily
  participant T as NoteP Video
  App->>H: 启动（带已信任设备摘要）
  H->>T: USB 识别为 MTP，发送 AOA 切换请求
  Note over T: 平板 USB 重新初始化，约 10 秒
  T-->>H: 以配件模式重新出现
  H->>T: 挑战（随机会话号，单独 10 字节）
  T-->>H: HELLO（带会话号和能力位）
  H->>T: SIZE、CONFIG、视频帧
  T-->>H: 回执、触点（都带会话号）
  Note over H,T: 拔线或睡眠 → 进程退出 → 菜单栏应用稍后重启它
```

**会话号（AD-3）** 保证上一轮连接遗留的回执或触点不会作用到新连接。平板重新打开 USB 时，会先丢掉挑战之前读到的旧数据。

**协议一起升级（AD-4）。** 消息格式没有版本协商，改协议必须同时改 Mac 和平板并一起安装。唯一的兼容手段是 HELLO 里的能力位，目前只有“独立光标层”一位。

## 三、几条容易踩的硬约束 / Hard limits

| 约束 | 原因 | 对应 |
|---|---|---|
| Mac 发出的每次 USB 写入 ≤ 16383 字节、不是 512 的倍数，只有挑战是 10 字节；平板每条回复一次写完 | Android 6 配件读取会卡住或粘包 | AD-5 |
| 线上坐标一律用 1404 × 1872 原生像素 | 只有 Mac 知道虚拟屏当前位置和缩放 | AD-6 |
| 按下时确认虚拟屏上的目标窗口，手势中起点要在虚拟屏上、按住时目标要保持焦点，鼠标和滚轮事件只发到虚拟屏上的位置，翻页键直接发给目标程序；未信任设备不能操作 | 防止平板误点主屏 | AD-7 |
| 日常连接不依赖 ADB、Wi-Fi、Root | 平板关掉调试也要能用 | AD-8 |
| 不主动全刷，不改系统刷新模式；回执落后时有限补帧并强制关键帧 | 避免闪烁，也避免静止页卡住 | AD-9 |
| 登录自启只能用户在菜单里手动开 | 不擅自改用户设置 | AD-11 |
| 只采集自己创建的虚拟屏 | 防止采集或操作主屏 | AD-12 |

## 四、代码地图 / Where things live

| 想改的东西 | 看这里 | 测试 |
|---|---|---|
| 手势判定、坐标换算 | `poc/video/touch.h` | `tests/touch.c` |
| 重试退避、设备挑选、信任比对 | `poc/video/daily.h` | `tests/touch.c` |
| 采样节奏、静止停发 | `poc/video/sampling.h` | `tests/sampling.c` |
| 消息读写、会话号过滤 | `Wire.java`、`Output.java` | `TouchTest.java` |
| 墨水屏局部刷新 | `Refresh.java` | `RefreshTest.java` |
| USB 就绪判断、拔线提示 | `UsbState.java` | `UsbStateTest.java` |
| USB 握手、编码、主循环 | `host.m` | 实机 |
| 虚拟屏、采集、模拟点击 | `desktop.m` | 实机 |
| 菜单、托管、登录项 | `app.m` | 实机 |
| 平板生命周期 | `Main.java` | 实机 |

新的判断规则放进上面带测试的文件，`host.m`、`desktop.m`、`app.m`、`Main.java` 主要做系统调用。所有测试由 `bash poc/video/tests/run.sh` 驱动。

## 五、构建与发布 / Build and ship

```mermaid
flowchart LR
  BW[("Bitwarden<br/>video.p12")] -->|每次重启后先恢复并核对哈希| OUT["/private/tmp/eink-m1"]
  SDK["JDK 17 · Android SDK<br/>Homebrew / ~/Library"] --> Build["poc/video/build.sh"]
  OUT --> Build
  Build --> MacApp["NoteP.app<br/>退出旧版 → 替换 ~/Applications → 启动"]
  Build --> APK["video.apk<br/>adb install -r（需开调试）"]
```

两端签名必须保持不变（AD-10）：Mac 端复用已安装应用的证书，平板端用备份在 Bitwarden 的 `video.p12`。构建输出在 `/private/tmp`，重启会被清空；脚本缺密钥时会生成新密钥，导致无法覆盖安装，所以每次构建前都要先手动恢复并核对哈希。构建只产出文件，安装是手动步骤。

## 六、还没定的事 / Open questions

- `Info.plist` 写最低 macOS 13.0，实际编译产物要求 27.2。
- Mac 端 5 秒收不到平板消息会断开，平板端对 Mac 沉默没有超时。
- Mac 睡眠时拔线，实测出现过一次 NoteP 整机复位，原因未明（见 `deferred-work.md`）。
