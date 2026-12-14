# NoteP 与 Mac 的 AOA 双向通信实测

2026-12-14，macOS 27.2.1 arm64，BOOX Note Plus（NoteP，Android 6.0.1，API 23，32 位 ARM）。本包是 USB 通信验证程序，不包含屏幕串流功能。

## 结果

- Mac 以 USB 主机身份发起配件模式。协议版本 2，设备从 2207:0011 切换到 18d1:2d01，物理路径相同。使用接口 0 的 IN 0x81 和 OUT 0x06；接口 1 用于 ADB。
- Android 普通应用通过系统 USB 配件授权，先发送 NPA1。随后 40 轮，每轮 Mac 发出随机帧，平板检查序号和 SHA-256，再回传包含该摘要及平板新生成随机数的帧。Mac 校验后回传平板帧摘要，平板再核对并通知 Mac 完成。摘要用于检查数据一致性，不提供加密或配对认证。
- 帧长 127、1021、4093、8191、16381 字节，各 8 轮。每方向测试帧 238504 字节（含帧内标记和摘要，不含开场和独立回执），全部匹配。Mac 计时 0.123 秒，从收到开场消息开始。原始日志留在本地，复测用 adb -d logcat -s NotePCheck:I 查看平板结果。短时结果不能当作视频延迟或持续吞吐量。
- Android 端未申请网络权限或 Root。测试结束已卸载应用；普通 Shell 切回 USB 模式未成功，随后用已有 Root 恢复至 mtp,adb 并确认。

## 复测

AndroidManifest.xml、res 和 Main.java 为测试应用源码，在干净副本中将 JDK 17 放在 ../jdk/Contents/Home，Android 23 平台放在 android-6.0，Build Tools 35.0.0 放在 android-15。先运行 `mkdir -p classes dex && bash build.sh` 生成 NoteP-USB.apk。重建会生成新的本地测试签名。
Mac 端使用 Apple Clang 和 Homebrew libusb，在本目录编译：

```sh
clang -O2 -I"$(brew --prefix libusb)/include/libusb-1.0" -L"$(brew --prefix libusb)/lib" host.c -lusb-1.0 -o host
adb -d install NoteP-USB.apk
adb -d shell am start -n local.notep.aoacheck/.Main
./host start
```

只接一台目标设备。允许平板上的配件请求，不必设置为默认应用。已经处于配件模式时用 ./host listen，必要时轻点平板上的测试页启动新一轮。完成后拔插数据线以退出配件模式。可用 adb -d uninstall local.notep.aoacheck 卸载测试包。
