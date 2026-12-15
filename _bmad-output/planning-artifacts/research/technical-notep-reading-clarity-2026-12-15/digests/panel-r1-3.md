# Note Plus 阅读清晰度与残影

| ID | claim | source URL | publisher | pub_date | accessed | confidence | class |
|---|---|---|---|---|---|---|---|
| P1 | 在 Note Pro/Note Plus/Note 组，V3.1 为 NeoReader 增加 Deep Refresh，用于处理全刷后仍残留的图像。V3.2 增加应用刷新模式批量管理、E Ink Center 和系统全刷频率选项（含 0，未定义其含义）。 | [Note 系列更新记录](https://downloads.boox.com/download/note) | Onyx International | 未标注，历史固件 | 2026-12-15 | 高，限版本记录 | 官方发布说明 |
| P2 | SDK 的 UpdateMode 中 GU 与 REGAL 均为 16 灰阶局刷，后者针对文字页面优化。GC 为 16 灰阶全刷。DU 和 ANIMATION 为黑白刷新，各自的 QUALITY 版本带抖动。另列的 UpdateOption 将 NORMAL 用于阅读，提示 REGAL 在深色背景可能轻闪、FAST 残影偏多、FAST_X 细节损失较多。 | [EPD Update Mode](https://github.com/onyx-intl/OnyxAndroidDemo/blob/master/doc/EPD-Update-Mode.md) | Onyx International | 未标注，master | 2026-12-15 | 高，限定义，设备表现未验证 | SDK 文档 |
| P3 | E Ink 描述残影为当前图像中仍可见前图内容。有限色阶下，量化将目标值映射至可显示值，空间抖动以相邻像素组合模拟中间灰，可能产生纹理。快速驱动可能仅提供黑白或少量中间态。 | [US20260301703A1，说明书](https://patents.google.com/patent/US20260301703A1/en) | USPTO，申请人 E Ink Corp | 2026-10-01 | 2026-12-15 | 中高，限机理，快速模式另见 P2 | 公开专利申请 |
| P4 | Leaf2 用户报告系统每页刷新与 KOReader 翻页不同步，有淡残影。改由应用每页刷新后出现色带和偶发闪烁。维护者指出其他设备表现有别，2024-09-15 以不计划处理关闭。 | [KOReader #11911](https://github.com/koreader/koreader/issues/11911) | KOReader 用户与维护者 | 2024-05-27 | 2026-12-15 | 单例，故障未独立验证，超过 24 个月 | 历史问题记录 |
| P5 | 关联的 Ultra C 提案作者称固件已修复黑白覆盖问题，2023-11-16 关闭提案，补丁未合并。此记录未证实 Leaf2 或 Note Plus 有同一修复。 | [android-luajit-launcher #435](https://github.com/koreader/android-luajit-launcher/pull/435) | KOReader 贡献者 hugleo | 2023-08-27 草稿，2023-11-16 结案 | 2026-12-15 | 单例，修复未独立验证，超过 24 个月 | 历史补丁讨论 |

## 验证线索与缺口

建议依据 P2、P3 固定目标页、像素位置、曝光和等待时间，用左右位置互换的黑色标记分别作前页。目标页预留对应空白，另放细字、斜线与灰阶条。交替重复，保存送显前的同一目标位图与实屏近照。空白处印迹随前页移动支持残影判断。始终贴着当前笔画的锯齿先查位图，若位图平滑而屏上中间灰丢失或出现点纹，再查显示模式。两种现象可能并存。

依据 P1、P2、P4，先记录实机固件与应用选项，每次只变一项，避免系统和应用同时控制翻页刷新。可先测阅读档，再测实机确有的 GU、REGAL，单独记录闪烁。测试不主动插入全刷或黑白清屏。无近一个月双来源证明该 Android 6 设备的接口支持、模式映射、刷新时机或零闪烁。现有材料也未披露 NeoReader 的私有渲染路径。
