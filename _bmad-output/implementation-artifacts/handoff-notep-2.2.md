# NoteP 2.2 交接 · 2026-12-15

用中文沟通。用户希望在 Claude Code 继续用 BMAD 推进。首要任务是从本地 main 复核 USB 重连改动，再把三项实机验收安排到同一轮重启。本次合并后，等用户准备好再重启或临时关闭调试。

## 从这里接手

在这台 Mac 的原项目根目录打开 Claude Code。先读 [AGENTS.md](../../AGENTS.md)、[项目规则](../../.agent/policy.md) 和 [视频链路实测记录](../../poc/video/README.md)。AGENTS 中的实测摘要停在早期阶段，近期结果见视频 README。先运行以下只读检查。

```sh
git status -sb
git log -4 --oneline
git merge-base --is-ancestor 87dfb72 main
git diff 87dfb72^ 87dfb72 -- poc/video
uv run --no-cache scripts/restore_bmad.py --check
```

交接基线为本地 `main`，从 `codex/m4-acceptance` 快进合并。交接时 GitHub 仓库为空，使用本机目录。开始修改前从 main 新建任务分支。BMAD 共享资产见 `eef9bb0`。此前 `1500261` 固定 Mac 签名，`d700858` 改善阅读画质和选字，`a520121` 分离光标并支持长按选字。另一个 `codex/notep-touch-daily` 工作树停在旧版本，保留原状。

**2.2 已安装，USB 修改在 `87dfb72`。** 复审范围是该提交的 `poc/video/` 下 AndroidManifest.xml、Info.plist、Main.java、README.md、app.m、desktop.m、host.m 共 7 个文件。未跟踪的 `.github/workflows/ci.yml` 是旧的失败占位文件，勿混入提交。

## BMAD 接续

项目已选择 BMAD 6.12.0，Claude 入口在 `.claude/skills/`。交接时 29 个技能、495 个运行文件均在。若新副本缺少工具，按项目规则用 `uv run --no-cache scripts/restore_bmad.py` 还原固定版本。无需重建项目规划。由用户显式调用 `/bmad-help` 定位下一步，推荐 `/bmad-code-review` 复核当前 7 个文件，后续修复可用 `/bmad-build-auto`。

- [M3–M4 规格](../specs/spec-notep-touch-daily/SPEC.md) 和 [验收矩阵](../specs/spec-notep-touch-daily/verification.md) 定义预期行为。[实施记录](spec-m3-m4-notep-touch-daily.md) 标记为 done，仍建议复审。逐条记录设备、连接模式、人工步骤、成功次数和耗时，缺证据的保留待验。
- [M2.5 规格](../specs/spec-notep-refresh/SPEC.md)、[刷新验收](../specs/spec-notep-refresh/verification.md)、[清晰度调研](../planning-artifacts/research/technical-notep-reading-clarity-2026-12-15/research.md) 和 [历史遗留项](deferred-work.md) 供后续优化使用。高熵大帧已有退档实测，先核对 README 再判断是否仍需处理。

## 已有结果与限制

Mac 通过 USB AOA 供电和传输。独立虚拟屏 702 × 936 逻辑点、1404 × 1872 像素，ScreenCaptureKit → VideoToolbox H.264 → NoteP Android 6 MediaCodec。日常使用独立于 ADB、Wi-Fi 和 Root。排查 USB 前读 [AOA 说明](../../poc/aoa/README.md)。

- 用户希望平时保留 USB 调试。旧版调试开启时两轮物理拔插，从 MTP 服务启动到提交首帧约 13.5、13.6 秒，另一次授权重试约 54.6 秒。关闭调试后曾遇到既不充电也不枚举，原因未定。
- 2.2 改用 libusb 热插拔通知，保留唯一设备、端口、身份和权限校验。握手允许迟到授权，按最新随机会话号匹配。Mac 菜单展开时仍可重试，分辨率就绪即启动采集。平板读写失败后有 1.5 秒保护期，防止 Android 延迟更新 USB 状态时重开旧配件。复审重点包括旧广播、快速拔插、迟到握手与中途撤销授权。
- 已通过 `bash poc/video/tests/run.sh`、`bash poc/video/build.sh`、签名检查及原位升级。调试开启时，诊断命令临时切回 MTP 后自动恢复，完整往返 24.082 秒，配件模式请求到提交首帧 12.482 秒，其中已授权到首帧 1.476 秒。约 10 秒在平板 FunctionFS 就绪之前，确切阻塞函数未知。软件切换与物理拔插计时起点不同，2.2 实际拔插提速待测。首帧提交时间也不代表墨水屏完成刷新。
- 用户确认远处文字随鼠标抖动已改善，长按后拖动可选字，最近画质及拖选改善明显。没有实体翻页键。保留静止停发、独立光标、默认关闭额外刷新，尽量避免闪屏及全刷。后续用同页实测排查传输和 NoteP，用户提到 spacedesk 没有同类问题。先收尾日常连接，再优化文字边缘。

## 下一轮实机验收

**重启前**先核对本机安装位置 `~/Applications/NoteP.app` 和登录项状态。固定签名由 `poc/video/sign-mac.sh` 复用。Android 覆盖安装依赖 `/private/tmp/eink-m1/video.p12`，交接时仅确认该临时路径存在。重启前核对是否已有安全的持久备份，避免丢失原签名。勿将密钥加入项目。构建输出及 SDK 也在该临时目录，重启后先检查。正常测试直接使用已安装的 2.2，勿同时启动命令行视频进程。

1. 用户准备好并开启“登录时打开”后，保持接线重启 Mac 一次。登录后记录自动启动、单实例、授权保留、出图与触控。关闭自启的反向验证需要另一次登录。
2. 同一登录会话验证睡眠唤醒、睡眠中拔线、唤醒后接回，检查窗口回收和点击滚动。先保留调试做物理拔插基线，记录插线至可见画面的时间。
3. 用户配合时临时关闭 NoteP 的 USB 调试和 Wi-Fi，验证纯有线拔插。无 ADB 时用 Mac USB 枚举、菜单状态和实体屏观察。若无充电或枚举，先查供电、线材和端口。结束后恢复用户原设置。

短测通常 5 分钟。数小时稳定性另排。复测后把结果补入视频 README 和 BMAD 验收记录，明确区分自动检查、物理实测和用户主观体验。
