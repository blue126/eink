# AGENTS.md

This file is the cross-agent policy source for this project. Agent-specific files may add harness instructions but must not duplicate or override it.

## Project policy

Read and follow `.agent/policy.md`: core rules, workflow selection, and the Git asset, branch, and worktree policy. Use it for purpose-based asset tracking, exclusions, and pre-commit review, including shared hidden or generated assets. Installing the policy does not mean first-commit contents are verified; report what will be tracked, excluded, or reproduced and the review evidence separately.

## Repository authority

When `origin/main` exists, it is the eventual code authority. Do not assume an `origin` remote exists in a newly initialized project.

Never develop, commit, or push directly on `main` or `master`. Use a purpose-specific branch and verify changes before publishing.

Follow [Task worktree lifecycle](.agent/policy.md#task-worktree-lifecycle) for Agent-created task worktrees and local branches: inspect leftovers at task start and clean up after merge only when every check passes. Merge requires explicit user authorization; never force-push or discard user work. Preserve resources when checks fail, and leave runtime-managed worktrees to their runtime.

## Workflow mode

Known workflow modes are `none`, `github-workflow`, `superpowers`, and `bmad`. The active one is `workflow_id` in `.agent/bootstrap.yml`; without that file it is `none`. Workflow execution is opt-in and mutually exclusive: never run more than one workflow for the same task.

Installing components, detecting existing installations, and activating a workflow are separate decisions. Installed files do not authorize workflow execution. If incompatible workflows are requested, stop and ask the user to choose one.

Interactive installers must be run by the user in a regular terminal. Never run them in an Agent-owned PTY, clear `AI_AGENT` or `CODEX_*` detection variables, or add unsolicited `--all`, `-y`, or `-g`.

## Governance and review

`.agent/bootstrap.yml` exists only when it records something: an adopted workflow, the chosen AI pull-request reviewer, a verified Superpowers installation, or governance configuration.

- `components.ai_reviewer` (`claude` or `codex`) records which AI reviewer the user wants on pull requests. It is a reminder only: it does not authorize installing a GitHub App, enabling a service, configuring authentication or secrets, or changing remote settings. The user sets the reviewer up themselves.
- A `governance:` block, with `.agent/governance/sensitive-paths.txt`, appears only after governance is turned on. Read the sensitive-path list before proposing changes to CI configuration, rulesets, or bootstrap configuration; it is an input to human review, not a secret scanner. These files are not evidence that validation, review, or branch protection is active. Missing evidence stays pending or blocked and must never be reported as verified.

## Project-specific instructions

Add durable project-specific commands, architecture constraints, and validation requirements below this heading.

<!-- bmad:context -->
<!-- Verified 2026-12-14 against the uncommitted working tree (no HEAD yet). Managed by bmad-project-context. Refresh replaces this block. Keep manual rules outside it. -->

## eink · NoteP 有线副屏

Mac 负责供电和 USB AOA 主机，NoteP 使用 USB 2.0 High-Speed、RK3288、32 位 ARMv7、Android 6.0.1 / API 23。Mac 用 VideoToolbox 编码 H.264 Baseline，无 B 帧，NoteP 用 MediaCodec 硬解到 SurfaceView。技术选型和备选方案见 README.md，残影优化规格位于 _bmad-output/specs/spec-notep-refresh/。

## 开发入口

- 排查 USB 时先读 poc/aoa/README.md，保留 M0 双向 40/40 校验基准。在干净副本重建，避免覆盖随附 APK。
- 修改视频链路前读 poc/video/README.md。配套修改 host.m 和 Main.java，当前只采用 Spanly 协议子集。Screenlet 仅作参考。
- 修改桌面采集时检查 poc/video/desktop.m。只用 ScreenCaptureKit 捕获新建的独立副屏。macOS 升级后复测非公开 CGVirtualDisplay 接口。
- 修改刷新策略前读 _bmad-output/specs/spec-notep-refresh/ 下的 SPEC.md 和 verification.md。用实体屏同页对照判断残影。

## 运行与验收

- 从仓库根运行 `bash poc/video/build.sh`。使用 Xcode、Homebrew libusb、JDK 17、Android 23 和 Build Tools 35.0.0。保留输出目录的调试签名供覆盖安装。
- 在构建输出目录用 `./video listen 300 1404` 验收原生测试图，`./video listen 300 desktop` 验收桌面。MTP 模式将 `listen` 改为 `start`。省略最后一项默认宽度为 768。
- 对照 M1 原生 5 分钟基线：目标 10 fps，实测 9.93 fps，2979 帧全部确认，另跳过 21 个时隙。平均回执 55.2 ms 只计至提交显示后的回程，物理刷新延迟另测。
- 对照 M2 的窗口 179/179 和 PDF 98/98 回执。正常退出后窗口已回收，物理拔线恢复、触控及关闭 USB 调试后的日常运行仍待验证。

## 跨端约束与已知问题

- 保持日常显示独立于 Root、ADB 和 Wi-Fi。ADB 可用于安装和采样。
- 区分 702 × 936 逻辑点与 1404 × 1872 像素。映射坐标时使用实际副屏原点，覆盖负坐标。
- USB 单次写入最多 16383 字节，避开 512 的整数倍。按消息长度重组，Android 6 配件读取避开会触发 EINVAL 的 FIONREAD。
- 丢帧恢复时为关键帧的下一帧保留空间。四帧窗口内已有两帧未确认时强制发关键帧，等到最后一个空位曾导致回执超时。

<!-- /bmad:context -->
