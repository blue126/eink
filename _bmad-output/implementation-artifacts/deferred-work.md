- source_spec: `spec-m2-5-notep-refresh.md`
  summary: 未验证 / medium — 检查高熵画面是否可能超过 Android 每帧 1 MiB 上限。
  evidence: 视频码率不是单帧上限。需记录高细节桌面关键帧及解码输入缓冲大小。
- source_spec: `spec-m2-5-notep-refresh.md`
  summary: 未验证 / medium — 持续落后一帧的解码器可能让最后补帧收不到回执。
  evidence: 现有 NoteP 试验能收齐回执，若有稳定滞后样本需区分最后内容帧与补帧，继续保留真实 ACK 计数。

2026-12-15 复核：以上两项 M2.5 遗留仍无复现样本。超大帧已有 0.60 至 0.00 的重编码退档，但未见真机触发记录。用户决定在出现复现前暂缓，不新增观测代码。

## Deferred from: code review of SPEC.md (87dfb72, 2026-12-15)

- source_spec: `spec-notep-touch-daily/SPEC.md`
  summary: 未验证 / medium — `host.m` 切换后 MTP 仍可见满 2 秒即 `deny(RETRY,"NoteP still in MTP")`，Mac 若迟于 2 秒移除旧 MTP 设备，会反复重发 AOA start、打断正在进行的切换。
  evidence: 物理拔插（调试开/关各一次）时检查 helper 日志是否出现 "NoteP still in MTP"，并记录 AOA start 到旧设备消失的间隔。
- source_spec: `spec-notep-touch-daily/SPEC.md`
  summary: 未验证 / medium — `Main.java finishSession` 的 1.5 秒保护期是固定时长，粘性 USB_STATE 若超过 1.5 秒仍为 configured，会再次重开旧配件（README 12:24 事故，实测滞后约 0.96 秒）。
  evidence: 多次物理拔插与软件切换中记录 EIO 到断开状态广播的间隔；若接近或超过 1.5 秒，改为要求会话结束后先收到一次 USB_STATE 变化。
- source_spec: `spec-notep-touch-daily/SPEC.md`
  summary: 未验证 / medium — `Main.java` USB_STATE 未就绪分支不重置 `asked`；若断开时只有 USB_STATE、没有 ACCESSORY_DETACHED，下次接入不会自动弹出授权框，需要手动轻点。修复为一行 `asked=false`。
  evidence: 软件切换和物理拔插时用 logcat 确认 ACCESSORY_DETACHED 是否总在 USB_STATE 断开后送达。
- source_spec: `spec-notep-touch-daily/SPEC.md`
  summary: 未验证 / medium — `host.m` 每 2 秒更换挑战且只接受最新响应；平板 READY 往返若持续超过 2 秒，握手会空转到 30 秒超时。
  evidence: 晚开平板应用、首次授权弹窗时记录挑战发送到 READY 的往返时间；可加 "stale READY ignored" 计数。
- source_spec: `spec-notep-touch-daily/SPEC.md`
  summary: 未验证 / medium — `Main.java probe` 的异常路径（openAccessory 抛出）只走 `reopen`，不设 `retryAfter`，可能在 500 ms 后再碰旧配件。
  evidence: 确认 Android 6 对旧配件 openAccessory 是抛异常还是阻塞；logcat 搜 "USB 配件已变化"。
- source_spec: `spec-notep-touch-daily/SPEC.md`
  summary: 测试缺口 — `retryAfter` 保护期与清除、Mac 侧 2 秒 MTP 快速失败 / 20 秒空端口窗口 / 挑战轮换均无自动测试，仅有人工实测。
  evidence: 需要为 Main 引入类似 `Refresh.Ui` 的调度抽象，或把 host 的截止与 epoch 规则抽到可被 `tests/touch.c` 引用的头文件。
- source_spec: `spec-notep-touch-daily/SPEC.md`
  summary: 待实测 — M3/M4 验收矩阵没有任何行标记已测；README 2.2 仅含调试开启的软件切换。物理拔插、登录自启、睡眠唤醒、关闭调试纯有线等仍待验。
  evidence: 按 README“合并验收安排”实机执行并回填 verification.md。

## Deferred from: 2.3 hardware acceptance (2026-12-15)

- source_spec: `spec-notep-touch-daily/SPEC.md`
  summary: 未定 / medium — Mac 睡眠中物理拔线时 NoteP 整机重启，last_kmsg 停在拔线前的电池记录，无 panic、看门狗或 USB 驱动错误。插回后自动恢复。Mac 唤醒状态下拔线及关闭调试的 3 次拔插均未复现。
  evidence: 依次复现三组以区分来源：强制停止 NoteP Video 并改为 MTP 或仅充电；退出 Mac 菜单应用但保留配件模式；更换线材、端口或经集线器。复现时用 Wi-Fi adb 持续读取 dmesg 和 logcat，抓取复位前日志。若仍无日志，按固件或硬件复位处理，在 README 注明避免睡眠中拔线。用户决定暂缓，后续复线时处理。
