---
title: 'M3–M4 NoteP 触控与日常连接 / Touch and daily use'
type: feature
created: '2026-12-15'
baseline_revision: 8068a5a7a807dffc0d1b86b1e26dd410c21a53f6
status: done
review_loop_iteration: 0
followup_review_recommended: false
context:
  - '{project-root}/poc/video/README.md'
warnings: [multiple-goals]
deferred:
  - summary: >-
      Synchronous Accessibility calls in desktop.m control() may stall USB reads during a long-press drag and overflow the tablet's 32-entry output queue.
    evidence: |-
      maybe-false. Record control() duration and any "USB 输出积压" status during hardware long-press drags on PDF and calibre.
    location: >-
      poc/video/desktop.m control(); poc/video/Output.java offer()
    severity: medium (unverified)
  - summary: >-
      Automated tests cover only pure logic; login item, sleep/wake and physical replug with debugging and Wi-Fi off are still pending, and the no-debug replug is recorded as failed.
    evidence: |-
      README and verification.md list these rows as pending or failed. Settle with the planned hardware acceptance run.
    location: >-
      _bmad-output/specs/spec-notep-touch-daily/verification.md
    severity: medium
  - summary: >-
      The accessory identity strings sent by host.m and checked by Main.open have no shared contract test.
    evidence: |-
      grep finds the strings only in host.m and Main.java. Extract shared constants and a pure matcher.
    location: >-
      poc/video/host.m setup(); poc/video/Main.java open()
    severity: medium
  - summary: >-
      Tablet reconnect backoff and the 1.5 s post-EIO guard are untested, while README claims retry conditions are covered.
    evidence: |-
      No test references reopen, retryAfter or retryDelay on the Java side. Needs a scheduling abstraction like Refresh.Ui; narrow the README claim to the Mac side meanwhile.
    location: >-
      poc/video/Main.java reopen()/probe()/finishSession()
    severity: medium
  - summary: >-
      The helper-to-menu stdout line protocol (HELD, RELEASED, VERIFIED, PAIR) has no round-trip test.
    evidence: |-
      No test references these strings. Move parsing into a pure header shared with the printer.
    location: >-
      poc/video/app.m line:; poc/video/desktop.m mouse()
    severity: medium
---

<intent-contract>

## Intent

**Problem:** A timed, view-only Mac desktop leaves a NoteP reader dependent on the Mac for every gesture and reconnect. 用户没有实体翻页键。

**Approach:** Deliver M3 single-finger control first, then M4 plug-and-read with an optional Mac login item. 用户可选择开启或关闭登录自启。

## Boundaries & Constraints

**Always:** One authorized NoteP over USB AOA. Keep API 23 ARMv7, 702×936 logical points / 1404×1872 portrait pixels, independent capture, H.264, idle suppression and existing CLI diagnostics. First install and OS prompts may need the user. Click may focus the target. No synthetic input outside the active independent display. Preserve original M0.

**Never:** No runtime dependency on ADB, Wi-Fi, root or a manual script. No implicit login registration or global settings changes. Defer glyph optimization, retain default refresh off.

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|---|---|---|---|
| Point | Tap inside active image after idle | One click at current logical location including negative origin | Reject margins, non-desktop, invalid data or stale session |
| Read | Vertical swipe, horizontal left/right, hold then move | Natural scroll, next/previous page once, drag respectively | Suppress tap after motion, ignore ambiguous multitouch |
| Cancel | Loss of touch, focus target, screen or transport | Cancel, release any pressed button, clear old input | No stray click or main screen key |
| Connect | Launch before/after cable, cold or accessory state | One active session, no timer | Wait or show actionable status on missing permissions, ambiguity or refusal |
| Recover | Unplug, sleep, wake or restart one peer | Reap old session, retry when eligible and restore input/video | Bounded retries with backoff, no duplicate monitors or repeated permission prompts |

</intent-contract>

## Code Map

- Implementation branch `codex/notep-touch-daily`. Project context is in `AGENTS.md`, `.agent/policy.md` and the [acceptance matrix](../specs/spec-notep-touch-daily/verification.md).
- poc/video/Main.java:40–68 sizes SurfaceView; probe and stream handle permission and HELLO, output thread writes ACK. Use view-local coordinates and serialize outbound messages without blocking UI.
- poc/video/host.m:15–71 USB discovery and handshake, receiveAck:163 and sampling loop:231 only read with pending video. desktop.m independent(), displayID and CGDisplayBounds guard capture. Virtual display may live until process exit. poc/aoa/host.c demonstrates USB port path.
- `poc/video/build.sh` lists sources explicitly. Keep local tools and the debug signing key outside Git.

## Tasks & Acceptance

**Execution:**
- [x] `poc/video/Main.java`, `poc/video/host.m`, `poc/video/desktop.{h,m}` and adjacent helpers — implement desktop-only touch negotiation, bounded ordered dispatch independent of ACK traffic, gesture disambiguation, current screen mapping and permission checks. Guard page actions by actual target/focus. Release on teardown.
- [x] `poc/video/host.m`, `poc/video/Main.java`, `poc/video/AndroidManifest.xml` and adjacent Mac app sources — add daily session supervision, device identity checks, explicit failure status, re-handshake even on an existing cable, sleep and detach recovery. Provide accessible status menu, start/stop or retry, quit and opt-in login toggle.
- [x] `poc/video/build.sh` and adjacent packaging files — reproducible runnable Mac app and APK, preserve diagnostic entry points.
- [x] `poc/video/tests/run.sh` and tests — exercise every matrix row including mixed ACK/input and idle first touch, permission refusal and recovery state transitions.
- [x] `poc/video/README.md` and `README.md` — Chinese instructions for setup, permissions, controls, login, recovery, verification and limitations.

**Acceptance Criteria:**
- Given a live desktop, when tapping four corners and center including HiDPI and negative positions, then each visible target responds once and outside taps do nothing.
- Given PDF and calibre, when swiping, tapping and long-press dragging after idle, then the intended visible page or control responds without duplicate clicks or stuck input.
- Given permissions and selected login preference, when logging in and attaching NoteP, then the app respects that preference, creates one usable screen without terminal actions and stays connected beyond test duration.
- Given three cable cycles and sleep/wake with debugging and Wi-Fi off, when reconnecting, then old windows remain retrievable and video and touch resume without manual repair.

## Spec Change Log

## Review Triage Log

### 2026-12-15 — Review pass
- verdicts: 32 findings — high 13, medium 15, low 2, false 2, maybe-false 0
- findings:
  - `[high]` `[patch]` B1 半帧吞握手 — Wire 按独立 10 字节传输识别重启，主机分片避开该长度，截断帧测试通过。
  - `[high]` `[patch]` B2 CLI 未信任可触控 — 改为匹配菜单已确认摘要，未匹配只显示。
  - `[medium]` `[patch]` B3 探测可重复建屏 — probe 和桌面共用独占锁。
  - `[high]` `[patch]` B4 积压输入 — 先检查所有返回包的时间间隔，再更新时间。
  - `[medium]` `[patch]` B5 写阻塞影响拖动释放 — 写入超时缩至 350 ms，分片间检查停止与输入；线程失去调度时无硬实时保证。
  - `[high]` `[patch]` B6 强杀绕过释放 — 监督端记录 HELD 和 RELEASED，异常结束后向原进程补发松开。
  - `[high]` `[patch]` B7 无目标仍可点击 — 初始命中失败取消，抬手再核对原窗口。
  - `[medium]` `[patch]` B8 拒绝操作无提示 — TARGET_LOST 与 TARGET_OK 更新菜单。
  - `[high]` `[patch]` B9 清理后首帧恢复触控 — 先使 refresh 失效，首帧回调再次核对会话。
  - `[high]` `[patch]` B10 旧解码错误关闭新会话 — 错误回调核对 fd 和 refresh，旧输出按 epoch 丢弃。
  - `[medium]` `[patch]` B11 会话失活与睡眠交叉 — 独立标记，均恢复后才启动。
  - `[medium]` `[patch]` B12 过期确认替换偏好 — 待核验摘要仅在唯一设备握手成功后保存。
  - `[medium]` `[patch]` B13 会话测试不足 — 新增握手时序、半帧、过期输入、释放及独立状态测试。
  - `[high]` `[patch]` E1 半帧重连 — 生产 Wire 处理重启包，读取负载期间也可重握。
  - `[medium]` `[patch]` E2 打开配件时拔线 — 捕获过期配件和授权异常，进入重试。
  - `[high]` `[patch]` E3 关闭与首帧竞争 — 清理前失效，停止旧输出。
  - `[high]` `[patch]` E4 旧 ACK 掩盖超时 — acceptInput 在 ACK、心跳和触控前统一检查。
  - `[high]` `[patch]` E5 点按窗口替换 — 按下及释放都核对目标。
  - `[high]` `[patch]` E6 异常退出后仍按下 — 监督端补发且 takeRelease 只取一次。
  - `[medium]` `[patch]` E7 非活跃会话误启动 — 分别跟踪 inactive 和 asleep。
  - `[medium]` `[patch]` E8 等待时权限撤销 — 切换前及等待过程中重新检查授权与停止信号。
  - `[low]` `[patch]` E9 系统时钟回调 — 使用 systemUptime 计算重试期限。
  - `[low]` `[patch]` E10 长会话时隙溢出 — 采样时隙改为 64 位。
  - `[medium]` `[patch]` E11 缺端到端验证 — 增加共用决策测试和独立屏实测，硬件矩阵未完成项已列出。
  - `[medium]` `[patch]` G1 静止首触缺测试 — 测试生产 pollInput 与 acceptInput，另测静止五秒后实际回传。
  - `[medium]` `[patch]` G2 目标和松开缺测试 — 使用 targetMatches 和 takeRelease 检查窗口隔离、单次释放。
  - `[medium]` `[patch]` G3 配对未覆盖 — 增加 selectCandidate 和 approved 的拒绝与允许组合。
  - `[medium]` `[patch]` G4 重握手未覆盖 — 测试真实 Wire 读取的重复挑战、SIZE、半帧和 STOP。
  - `[high]` `[patch]` G5 旧触控回调 — 清理在先，旧首帧不再挂接监听。
  - `[false]` `[reject]` I1 登录自启可选 — 用户要求可选，未运行且未选自启时不自动拉起符合约定。
  - `[medium]` `[patch]` I2 桌面与物理验收证据不足 — 已补充五点与真实 PDF、calibre 和连接中断记录，未取得的正式授权与物理复测不计通过。
  - `[false]` `[reject]` I3 画质与流程记录 — 最新指令明确延期毛刺处理，BMAD 过程证据位于主工作区的自动规格。

### 2026-12-15 — Review pass (follow-up, diff 8068a5a..f0f694e, poc/video)
- verdicts: 29 findings — high 0, medium 9, low 11, false 5, maybe-false 4
- findings:
  - `[low]` `[reject]` 盲审：STOP 可插入 FRAME 分片中间 — 属实，但 Mac 进程随即退出，平板读到 EIO 后正常重连，不会挂起；修复需加跨函数状态。
  - `[low]` `[patch]` 盲审：信号退出码与 Failure 枚举冲突 — app.m 对 NSTaskTerminationReasonUncaughtSignal 传 -1，走通用“连接中断”提示。
  - `[medium]` `[patch]` 盲审：TABLET/RETRY 退出清除待确认信任 — finished: 仅在非 TABLET、非 RETRY 时清 pendingID；保存仍须 VERIFIED 摘要匹配。
  - `[maybe-false]` `[defer]` 盲审：同步 AX 调用阻塞 USB 读取，拖动中平板队列溢出 — 需实机长按拖动时记录 control() 耗时与“USB 输出积压”。
  - `[low]` `[reject]` 盲审：build.sh 每次保留 previous.app 构建目录 — 有意保留回滚副本，清理策略需另定。
  - `[maybe-false]` `[reject]` 盲审：光标更新绑定采样节奏 — 未证明可感知延迟，若属实仅为 low。
  - `[maybe-false]` `[reject]` 盲审：Pointer.invalidate 全屏重绘 — Onyx 局部刷新行为未知，若属实仅为 low。
  - `[low]` `[patch]` 盲审：README 协议段过时 — 补充 0–32 号消息负载表并说明不再兼容 Spanly 客户端。
  - `[low]` `[reject]` 盲审：配件描述仍为 “M1”、URI 为空 — 纯显示文本，平板不校验。
  - `[low]` `[reject]` 盲审：权限请求 if/else 链需点两次 — 依次请求系统弹窗，影响轻微。
  - `[medium]` `[defer]` 盲审：Main/app/desktop 关键逻辑无自动测试 — 与验证缺口 V4、V5 同源，见 deferred。
  - `[low]` `[reject]` 盲审：sign-mac.sh 私钥缺失或证书重复时报错不清 — set -e 已中止并输出 codesign 错误。
  - `[false]` `[reject]` 盲审：Wire.negotiate 无超时导致平板永久等待 — Mac 端重启助手会发送新挑战触发 Restart，恢复不依赖平板超时。
  - `[medium]` `[patch]` 验证缺口：Output 写失败路径未测 — TouchTest.writeFailures 覆盖当前会话失败一次与旧会话失败忽略；HELLO 偏移改错时测试失败（已做变异验证）。
  - `[medium]` `[patch]` 验证缺口：Wire 新描述符丢弃旧传输分支未测 — TouchTest.staleTransfers 先送旧 FRAME 和 STOP；删去 index=limit 时测试失败（已做变异验证）。
  - `[medium]` `[defer]` 验证缺口：host.m 配件标识与 Main.open 校验无契约测试 — 需抽出共享常量与纯匹配函数。
  - `[medium]` `[defer]` 验证缺口：平板重连退避、1.5 秒保护期无测试，README 称已覆盖重试条件 — 需类似 Refresh.Ui 的调度抽象；README 表述待收窄到 Mac 侧。
  - `[medium]` `[defer]` 验证缺口：助手 stdout 行协议（HELD/RELEASED/VERIFIED）无往返测试 — 需把解析移到可测试头文件。
  - `[low]` `[reject]` 边界：STOP 插入分片中间 — 同盲审第 1 条。
  - `[low]` `[patch]` 边界：信号退出码误映射 — 同盲审第 2 条，已修。
  - `[medium]` `[patch]` 边界：按钮上静止长按后抖动抬手会点击 — touch.h 对 20 px 内停留的抬手报 GRAB(UP)，desktop.m 原判断只认坐标完全相同；改为 UP 也按静止处理并取消。
  - `[maybe-false]` `[defer]` 边界：AX 同步调用拖垮输入队列 — 同盲审第 4 条。
  - `[low]` `[reject]` 边界：dup/fdopen 失败导致管道不排空 — 实际几乎不会发生，修复需新增分支。
  - `[low]` `[reject]` 边界：codesign 提取证书失败无提示 — 同盲审 sign-mac 条。
  - `[medium]` `[defer]` 意图对齐：自动测试只覆盖纯逻辑层，登录自启、睡眠唤醒、关闭调试物理拔插仍待验或失败 — 需按 verification.md 实机验收。
  - `[false]` `[reject]` 意图对齐：画质与选字工作超出 M3/M4 — 用户在实测中明确要求，且非字形优化。
  - `[false]` `[reject]` 意图对齐：M0 仅保留代码未保留互通 — poc/aoa 未改动，M0 自带接收端仍可运行，README 已说明切换需重插。
  - `[false]` `[reject]` 意图对齐：CLI 默认行为变化 — 命令全部保留，NOTEP_LEGACY_RATE 可恢复原码率。
  - `[false]` `[reject]` 意图对齐：按 PID 发送翻页键等不在副屏坐标 — 均先校验目标窗口位于独立副屏。

## Design Notes

Use recommended defaults for gestures. Prefer a separate session process for reliable screen disposal. A granted device may be waiting for SIZE instead of sending HELLO. Handle either state. Never change user privacy settings to run tests.

## Verification

- `bash poc/video/tests/run.sh` and `bash poc/video/build.sh` — pass and verify APK and app.
- 实机按 verification.md 检查。Automate on isolated test content where possible. Report pending physical steps honestly; do not simulate a pass. The lead runs device acceptance after implementation.


## Auto Run Result

- M3 touch, M4 daily Mac menu app and paired APK implemented in the linked checkout. 单指点击、横滑翻页、纵滑滚动、长按拖动，支持按需登录启动和恢复。
- README.md：日常入口与状态。poc/video/README.md：用法、复现、实机边界。以下路径均相对 poc/video。
- AndroidManifest.xml：版本。Main.java：配件生命周期和触摸。Touch.java：单指归一化。Wire.java：重握手与流解析。Output.java：串行输出。
- host.m：握手和回执复用。desktop.h：接口。desktop.m：独立屏及目标验证。touch.h：手势、逆向消息与释放。daily.h：设备与恢复状态。
- Info.plist：菜单应用标识。app.m：菜单、信任、登录与监督。build.sh：两端打包。
- tests/run.sh：集成入口。tests/TouchTest.java：Java 手势和握手。tests/touch.c：跨端混合消息、权限、坐标、目标、恢复。
- Review / 逐项结果见上表。high 13, medium 15, low 2, false 2, maybe-false 0。无推迟代码项。I1 与 I3 的拒绝理由见表。复审建议为 true，重点关注正式身份重握手、异常中止、跨窗口目标和辅助权限变化。
- Verification / 构建、签名、C/Java 边界及握手测试通过。临时适配 M0 标识的真机自动触摸测试通过，含 5 分钟 PDF 和 calibre 155/155。补丁后重测 USB 进程重启 29/29，独立 Mac 窗口五点及手势通过。
- 交付限制：正式包的首次权限、真实手指、关闭调试与 Wi-Fi 后物理插拔、登录项及睡眠唤醒待实机复核。当前需活动主屏。未推送。

- Local commit / 开发分支提交：b33a85a9f6581d72f6a2db3f14b2250697504f4e。已核对全部 18 个差异文件与本地提交一致，开发工作树干净。

### 2026-12-15 follow-up pass (bmad-build-auto)

- Summary / 摘要：复审 8068a5a 以来 poc/video 全部改动，修复 6 项：按钮静止长按误点击、信号退出提示错误、慢授权丢弃信任选择、README 协议表，并补 Output 写失败与 Wire 旧传输两项测试。
- Files changed / 改动文件：
  - `poc/video/desktop.m` — GRAB(UP) 在非文本目标上按静止长按处理，不再按下再松开。
  - `poc/video/app.m` — 信号终止传 -1；TABLET、RETRY 退出保留待确认信任。
  - `poc/video/README.md` — 协议消息负载表，说明不兼容 Spanly 客户端。
  - `poc/video/tests/TouchTest.java` — writeFailures、staleTransfers。
- Review findings / 复审结果：29 条：patch 7 行（合并为 6 项，medium 4、low 2），defer 7 行（合并为 5 条 deferred），reject 15 行（理由见 Review Triage Log）。本轮未修补 high，按后续复审规则 followup_review_recommended=false。
- Verification / 验证：`bash poc/video/tests/run.sh` 通过；两项新测试分别对 HELLO 偏移和 `index=limit` 做变异，均失败退出（exit 1）。`build.sh` 以临时 OUT 目录构建成功，无编译警告，APK 校验通过。实机未复测。
- Residual risks / 残余风险：桌面长按与信任流程修复未经实机；物理拔插、睡眠唤醒、登录自启和关闭调试纯有线仍待验收；AX 同步调用的输入积压未实测。

## M4 交付复核 / Acceptance follow-up · 2026-12-15

- CAP-4：NoteP 上的 rk30board USB 启动配置给出 MTP 000F 与 MTP+ADB 0011。旧候选表只接受后者。新增断言复现后修复，保留产品名、摘要及物理端口检查。关闭调试下的接线仍待测。
- CAP-3、CAP-5：没有独立主屏时 probe 返回独立错误码 16；临时主屏存在时，副屏以负坐标启动并取得画面。已安装的新版应用通过签名校验，菜单等待用户授予屏幕录制权限。
- 用已有 su 读取固件 USB 模式定义并退出 M0 测试会话，保留原持久配置。正式程序从 MTP+ADB 转入配件+ADB，未收到握手，180 秒后返回 14。ADB 重新连接后报告离线。不能将超时直接归因为用户拒绝。
- 实机剩余项见 [验收矩阵](../specs/spec-notep-touch-daily/verification.md)。用户完成 Mac 权限与首次配件确认后，优先复测正式会话，再进行插拔、睡眠与登录项验证。

## 正式连接验收 / Installed application · 2026-12-15 上午

- 使用个人应用程序目录中的 NoteP.app 及正式 NoteP Video 2.0。macOS 27.2.1 的设备控制开关曾显示已开，但本次启动时辅助功能请求返回拒绝。后来菜单显示“请确认当前连接的 NoteP”，10:47:07 进入“已连接，可触控”。未对系统授权数据库做任何修改。
- 一份菜单应用、一个视频子进程，2048 × 1152 主屏和独立 702 × 936 副屏。USB 从 MTP 加调试切换到 18D1:2D01，配件名为 NoteP Video。平板 Wi-Fi 设置为关闭，正式接收端使用 OMX.rk.video_decoder.avc，输出 1404 × 1872。此次由正式应用启动视频，ADB 用于只读观察。
- 测试 PDF 在副屏上记录到第 1、2、3 页及反向回到滚动位置 0。此轮未合成触控输入。单凭滚动位置不推断实际手势类型。

### 触控与光标复测 / Selection and cursor

- 用户实测：长按无法选文，单独移动鼠标时远处文字抖动。本次修复针对这两个交互现象，字体灰阶成因仍待后续确认。
- 首个 HOLD 在 500 ms 发出。Mac 按命中窗口、前台状态与阅读区角色处理。静止长按按选词处理，拖动扩展选区。过滤相同坐标和 20 ms 内的密集移动，松开仍传最终坐标。修复前重现过一次输入队列拥塞，修复后相同手势及跨词拖动正常。
- HELLO 新增本地指针能力。协商成功后视频不再录制指针，独立发送坐标，平板画箭头。空白处移动约 5 秒，视频帧数保持不变。文字增强、全刷和局刷默认均未开启。
- 正式菜单应用 11:02:17 报告已连接。11:02:31 打开的本地测试 PDF 记录到用户多次扩大选区，最大观测到 30 个字符；未向这一轮注入自动手势。最终实体屏文字稳定性以用户观察为准。
- 用户实机反馈：移动鼠标时远处文字已稳定，长按可以选字。拖选流畅度仍有改进空间，用户明确要求延后优化。此项反馈只覆盖指针引起的抖动与选字功能，未验证静态毛刺归因。

### CAP-5 物理拔插 / Cable cycles

用户选择保留 USB 调试，Wi-Fi 已关闭。通过 Mac USB 枚举、独立屏 ID、视频子进程及平板日志交叉检查。起点用设备侧 MTP 启动时间，终点用首帧提交时间，非面板物理刷新时间。

| 轮次 | MTP | 切换配件请求 | 接收端等待握手 | 首帧 | 结果 |
|---|---|---|---|---|---|
| 1 | 11:08:03.359 | 11:08:03.484 | 11:08:23.522 | 11:08:57.967 | 54.6 秒，经历超时与重试。窗口回收，副屏 102 → 103。不能确认全程无人工干预 |
| 2 | 11:10:08.130 | 11:10:08.884 | 11:10:20.171 | 11:10:21.645 | 13.5 秒，窗口回收，副屏 103 → 104 |
| 3 | 11:11:34.263 | 11:11:34.624 | 11:11:46.195 | 11:11:47.825 | 13.6 秒，窗口回收，副屏 104 → 105 |

三轮均恢复一块独立副屏，未发现副屏重复。第三轮内核单调时钟从 android_usb 禁用到 acc_bind_config 间隔 10.05 秒，再到 USB CONFIGURED 约 1.24 秒。日志不能单独证明这段等待由 ADB 引起。没有修改系统 USB 配置。保留调试的结果不覆盖无调试场景。未独立确认每一轮断开瞬间的手势类型。

### 无调试对照 / USB debugging comparison

- 平板休眠测试经系统键触发，观察到 Asleep → Awake，约 10 秒后菜单仍报告可触控，无重复副屏。没有测试 Mac 休眠和换用户登录。
- 11:15:12 Mac 记录 2207:000F，11:15:15 记录 18D1:2D00，11:15:16 独立副屏 106 出现。平板 Wi-Fi 原已关闭，用户临时关闭 USB 调试。测试 PDF 在 11:15:33 打开后，由用户滑动越过第一页到达第二页。
- 11:15:51.607 Mac USB 驱动报告物理连接丢失，测试文档回收。用户重新插线后原端口未观测到新的 USB 数据设备，未完成无调试拔插恢复。不能用上一步切换调试时的 3 秒连接耗时推算物理拔插的耗时，也不能据此确认或排除 ADB 延迟。用户已重新开启调试。

## 重启自启验收 / Login item after reboot · 2026-12-15

2.3 实机：开启登录自启并保持接线重启 Mac。自动启动单实例、授权保留、出图通过，用户确认触控和滚动正常，登录到首帧约 12.5 秒，证据见 `poc/video/README.md` “2.3 重启自启实测”。关闭自启的反向测试未实测，用户决定按通过关闭，如失败再重开。USB 调试仍开启，不代表关闭调试后的日常连接。

## 睡眠与纯有线验收 / Sleep and cable-only · 2026-12-15

- 保持接线睡眠约 9 秒后唤醒：通过，平板未重启。较长睡眠未测。
- Mac 睡眠中拔线：插回后自动恢复，但 NoteP 在拔线时整机重启，last_kmsg 无错误，根因未定。
- 手动切 MTP：约 23.5 秒恢复，两段约 11 秒均在平板 USB 初始化。
- 关闭 USB 调试和 Wi-Fi 物理拔插 3 次：均自动恢复，无弹窗和人工步骤，无精确计时。
- 拔线提示改为“USB 已断开，请插入数据线”，2.3.1 已安装，用户确认拔线后显示新提示。
- 详细记录见 `poc/video/README.md` 对应小节。
