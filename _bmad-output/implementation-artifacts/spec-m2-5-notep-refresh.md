---
title: 'M2.5 NoteP 阅读清晰度 / Reading clarity'
type: 'feature'
created: '2026-12-14'
baseline_commit: '194a3ab9a0c13c9e276e1927fa9e0ae8988444f0'
status: 'done'
route: 'dispatch'
review_loop_iteration: 0
context:
  - '{project-root}/_bmad-output/specs/spec-notep-refresh/SPEC.md'
  - '{project-root}/_bmad-output/specs/spec-notep-refresh/verification.md'
  - '{project-root}/poc/video/README.md'
---

<frozen-after-approval reason="human-owned intent — do not modify unless human renegotiates">

## Intent

**Problem:** NoteP 显示滚动文档后可能残留旧字和边框。当前桌面静止时仍重复发送相同画面，残影成因未确认。

**Approach:** 静止停发，运动时跟随最新画面。停读后自动改善清晰度，用同页实机对照判断效果。

## Boundaries & Constraints

**Always:** Mac 独立副屏 702 × 936 点、1404 × 1872 像素，10 fps 采样，USB AOA、H.264、API 23。保留非桌面模式、帧号连续性及解码回执。用普通应用运行。

**Never:** 不改全局刷新设置或固件，不依赖 Root、ADB 或 Wi-Fi 传输，不扩展触控或自动重连。

## I/O & Edge-Case Matrix

| Scenario | Input / State | Expected Output / Behavior | Error Handling |
|---|---|---|---|
| 静止 | 相同画面超过 4 秒 | 收完回执，停止重复帧 | 解码器等待后帧时有限补帧，超时明确报错 |
| 恢复 | 仅指针变化、滚动反向、翻页 | 自动更新至最新位置 | 积压跳过采样，保留关键帧后续空间 |
| 停读 | 画面稳定后又变化 | 取消过期刷新 | 接口缺失或拒绝时保留显示并记录 |
| 退出 | 延时期间断开、销毁画面 | 撤销待执行任务 | 旧会话不得刷新新画面 |

## Decisions / 体验决策

- 用户实测反馈全刷干扰阅读，取消自动全刷。根据用户对闪屏的反馈，默认不追加刷新，局部高清刷新可选，保留系统手动全刷。改善静止文字边缘杂色。
- 画面连续稳定 1 秒后恢复清晰。期间再次变化则重新计时，静止期间不重复刷新。
- 由用户在同一台 NoteP 上对照同一份 PDF，判断旧字和边框是否减轻、正文是否清晰，并确认滚动无持续积压。

</frozen-after-approval>

## Code Map

- `poc/video/desktop.m` 的 DesktopFrames 串行保存最新完整帧。保留独立屏检查，比较可见像素，排除行填充。
- `poc/video/host.m` 在 sent 自增前判断变化。保留四帧窗口、两个未确认帧时强制 IDR 以及最后 ACK。
- `poc/video/Main.java` 在 releaseOutputBuffer 后回 ACK。close 负责清理。固件有 View.refreshScreen(int)、View.getDefaultUpdateMode() 和 android.onyx.ViewUpdateHelper，权限及实际效果需验证。

## Tasks & Acceptance

**Execution:**
- [x] `poc/video/desktop.m`, `poc/video/desktop.h`, `poc/video/host.m` 实现内容去重、尾帧恢复和独立计数，避免静止阻塞。
- [x] `poc/video/Main.java` 探测本机模式，按真实时间合并刷新，校验会话与 Surface，兼容缺少接口的设备。
- [x] `poc/video/tests/` 添加可独立运行的边界测试，覆盖矩阵中的静止、恢复、积压、取消与降级。
- [x] `poc/video/README.md` 记录构建、实机对照结果与限制，区分静止抑制、时隙跳过、补帧和未确认帧。

**Acceptance Criteria:**
- Given 选用局刷且发生大幅翻页或滚动，when 画面稳定满 1 秒且接口可用，then 仅请求一次局部高清刷新，再次变化前不重复。
- Given 仅移动指针，when 停稳 1 秒，then 不触发全刷。
- Given 相同 PDF 与设备设置，when 基线及候选各运行 5 分钟，then 记录滚动跟随、停读及恢复，比较同一留白区域和正文。
- Given 基线无法复现残影，when 仅有 ACK 或截图，then 将物理改善标为未验证。
- Given 原有测试图模式，when 运行动态测试，then 帧号和动画继续正常更新并完成回执。

## Implementation Notes

- 基线与 GC16 中间版各 300 秒，读者确认抖动减轻，仍有边缘闪烁。关闭主动刷新后反馈闪烁基本消失，对比度增强反而显脏，已移除。静止字形与残影尚无通过结论。
- 设备支持 REGAL。默认静止停发，只有显式指定 NOTEP_REFRESH=regal 才尝试停稳后矩形刷新。详见 [实测](../../poc/video/README.md)。

- 审查修复已完成。发送完成后计补帧间隔，空闲 NOP 检测断开，固件调用移出回执锁。跨端标志、边界和定时测试通过。最终默认版真实 PDF 300 秒确认 841/841，跳过 10，抑制 2149。实体屏毛刺未确认解决。

## Spec Change Log

- 2026-12-14 用户实机反馈覆盖原 BBA 全刷决策。保留静止停发及 1 秒等待，取消自动全刷，检查正文边缘。

- 2026-12-15 用户反馈关闭额外刷新后闪烁基本消失。默认沿用该行为，1 秒的局刷策略仅用于可选 REGAL。保留原始抗锯齿。

## Review Triage Log

## Design Notes

使用单调时间判断静止。帧号推导的 PTS 无法反映停发时长。固件 scroll_refresh_delay=1000 仅作参考。无不可逆迁移或部署。

## Verification

- `bash poc/video/build.sh` 编译 Mac 端并验证 APK 签名。
- 输出目录运行 `./video listen 300 desktop`，按 verification.md 实机对照；MTP 模式用 start。

- Blind 1 · medium · patch — 已收齐 ACK 的静止段没有 USB 操作，拔线会延迟发现。补 NOP。
- Blind 2 · medium · patch — run 持锁调用固件，input 和 submitted 会阻塞。缩短临界区。
- Blind 3 · medium · patch — 补帧计时从采集前开始，编码耗时会挤占等待时间。分离发送完成时间。
- Blind 4 · maybe-false · defer — Android 已限制 1 MiB，缺少 6 Mb/s 编码产生超限帧的实例。需高熵画面实测。
- Blind 5 · medium · patch — 补较小变化到达已有定时器以及跳帧恢复的测试。
- Blind 6 · low · patch — 100×100 的 49 与 50 个像素阈值缺断言。
- Blind 7 · medium · patch — 现有完整轮次含 GC16，补最终默认组合验收。
- Edge 1 · medium · patch — 静止跳过发送时没有接口探测，与 Blind 1 同因。
- Edge 2 · medium · patch — 当前用采样时刻计算补发年龄，与 Blind 3 同因。
- Edge 3 · medium · patch — 同步方法内调用厂商接口会阻塞 ACK，与 Blind 2 同因。
- Edge 4 · maybe-false · defer — 实机有单次等候后帧，但未复现始终落后一帧的解码器。无回执时按规格有界退出，不能伪造确认。
- Edge 5 · medium · patch — 13 秒 REGAL 只能证明接口可调用，与 Blind 7 同因。
- Gap 1 · medium · patch — 原测试只在无待处理任务时发位 3，缺旧回调时序。
- Gap 2 · medium · patch — C 与 Java 的标志未跨端验证，默认可能误启局刷。
- Gap 3 · medium · patch — drain 退出和超时只在主循环判断，需注入时钟与回执测试。
