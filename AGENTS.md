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
<!-- Verified 2026-12-15 against feddf93. Managed by bmad-project-context; edits inside this block are replaced on refresh. Keep anything you want preserved outside the markers. -->

## eink · NoteP 有线副屏

Mac 负责供电和 USB AOA 主机，NoteP 使用 USB 2.0 High-Speed、RK3288、32 位 ARMv7、Android 6.0.1 / API 23。Mac 用 VideoToolbox 编码 H.264 Baseline，无 B 帧，NoteP 用 MediaCodec 硬解到 SurfaceView。Mac 端代码在 `poc/video/*.m`、`*.h`，平板端在 `poc/video/*.java`。规格与验收在 `_bmad-output/specs/`，跨端不变量见架构骨架 AD-1 至 AD-13。

## Policy

- 改消息格式或 AOA 身份时，同一次改动同时改 `host.m`、`Wire.java`、`Output.java`、`Main.java` 和 `poc/video/README.md` 消息表，同时升 `Info.plist` 与 `AndroidManifest.xml` 版本，两端一起安装（AD-4）。
- 保持日常显示独立于 Root、ADB 和 Wi-Fi。ADB 只用于安装和采样（AD-8）。

## Where things are

- 改跨端行为前读 `_bmad-output/planning-artifacts/architecture/architecture-eink-2026-12-15/ARCHITECTURE-SPINE.md`，改动按 AD 编号引用。
- 修改视频链路前读 `poc/video/README.md`。只采用 Spanly 协议子集，不引入其代码；Screenlet 仅作参考。
- 修改桌面采集时检查 `poc/video/desktop.m`。只用 ScreenCaptureKit 捕获新建的独立副屏。macOS 升级后复测非公开 `CGVirtualDisplay` 接口。
- 修改刷新策略前读 `_bmad-output/specs/spec-notep-refresh/` 下的 SPEC.md 和 verification.md。用实体屏同页对照判断残影。
- 排查 USB 时先读 `poc/aoa/README.md`，保留 M0 双向 40/40 校验基准。在干净副本重建，重建会生成新的测试签名。
- 暂缓问题记在 `_bmad-output/implementation-artifacts/deferred-work.md`，改到相关代码时先查。

## Running and verifying

- 从仓库根运行 `bash poc/video/build.sh`，使用 Xcode、Homebrew libusb、JDK 17、Android 23 和 Build Tools 35.0.0，环境变量见 `poc/video/README.md`“工具与命令”。保留输出目录的签名密钥供覆盖安装。
- `bash poc/video/tests/run.sh` 前先设 `JAVA_HOME`；未设时脚本去找 `$OUT/jdk`，通常不存在。
- 在构建输出目录用 `./video listen 300 1404` 验收原生测试图，`./video listen 300 desktop` 验收桌面。MTP 模式将 `listen` 改为 `start`。省略最后一项默认宽度为 768。
- 回归对照 `poc/video/README.md` 的 M1/M2 基线和 2.3 验收记录；实测结果写回该 README 和对应实施记录。

## Conventions that differ from defaults

- 区分 702 × 936 逻辑点与 1404 × 1872 像素。映射坐标时使用实际副屏原点，覆盖负坐标。
- USB 单次写入最多 16383 字节，避开 512 的整数倍；Mac 发出的 10 字节写入只能是挑战。按消息长度重组，Android 6 配件读取避开会触发 EINVAL 的 FIONREAD。
- 丢帧恢复时为关键帧的下一帧保留空间。四帧窗口内已有两帧未确认时强制发关键帧，等到最后一个空位曾导致回执超时。

## Known pitfalls

- NoteP.app 运行时不要另起 `./video`，桌面锁会报 BUSY；先从菜单退出 NoteP。
- 关闭 USB 调试后拿不到平板 logcat。需要精确计时时先开调试，并在记录中注明当时是否开着 adb。

<!-- /bmad:context -->
