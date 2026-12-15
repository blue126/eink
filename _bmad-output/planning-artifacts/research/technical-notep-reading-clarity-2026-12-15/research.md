---
title: 'technical research: NoteP 阅读清晰度与文字边缘'
type: 'technical'
topic: 'NoteP 阅读清晰度与文字边缘'
decision: '如何定位并减少毛刺，同时避免重新引入闪烁'
source: 'run'
status: complete
verified: 5
unverified: 5
preset: 'standard'
validation: 'normal'
created: '2026-12-15'
updated: '2026-12-15'
---

# NoteP 文字毛刺从哪里来？

决策目标是改善静止小字的清晰度，同时避免重新引入可见闪烁。

## 决策摘要 / Executive summary

**先在 Mac 上对照同一帧的编码前后字形。** 这项检查不需要刷新平板。如果编码前就有毛刺，优先修采集或渲染。若毛刺在解码后首次出现，再评估滚动停止后补发无损图像。若 Mac 解码图清晰，先查平板截图，再做实体屏前页对照。[1][11][12][14][19][21]

核验以论点为单位。已核验表示独立来源支持该机制，不代表设备兼容性已证实。未核实包括单一来源或缺少设备级交叉证据。

**已核验**　纯中性灰邻域中，色度抽样不能单独解释字缘毛刺。墨水屏的历史残留与灰阶纹理可能同时存在。[11][16][21][24]

**未核实**　公开证据无法确定这台 NoteP 的故障所在，也没有证明切换 REGAL 或补发静帧能同时改善清晰度和闪烁。[14][22][23]

**English summary.** Compare the same glyph before and after encoding at native pixel size. Test a lossless still only if the decoded frame loses detail. If the decoded image is clear, check the tablet screenshot before varying the preceding page on the physical display. The device-specific cause remains unconfirmed. [1][12][14][19][21]

## 采集端 / Capture

**已核验 · 高可信**　分别核对逻辑点、后备像素、流输出和指针。Apple 给出了区域换算与内容缩放的不同含义。OBS 整屏实现取目标显示模式的像素宽高，scap 另行设置源区域和指针。[1][2][3][5]

**待实测**　即使输出尺寸与面板一致，有效内容仍可能经历缩放。按步骤 A 检查有效区域、裁剪和缩放。Apple 对内容缩放的演示针对单窗口，整屏需记录实际可用的附件。[1][2][5]

**未核实 · 低可信**　PDFKit 分别列出视图抗锯齿与 PDF 内图像插值。矢量字和扫描图应分开测，不能据此推断 calibre 或 NeoReader 采用相同处理。[4]

## 传输与解码 / Codec

**已核验 · 高可信**　先检查文字边缘是否带颜色。若整个色度滤波范围内的每个像素都满足 R′=G′=B′，按所列公式，色差恒定。这里假设滤波保持常量。4:2:0 共享邻近像素的色差，但保留各自的亮度采样。此时单靠色度降采样解释不了灰阶笔画的毛刺。彩边和紧邻彩色背景的文字需要另测。[11][16][17]

**已核验 · 旧版资料**　有损 AVC 可量化亮度系数，即便纯灰阶也可能丢细节。规范和 x264 支持这一机制，无法证明 VideoToolbox 在某个字上损失了多少。[12][18] **未核实 · 低可信**　Apple 将平均码率定义为长期目标。只提高码率不能保证某个静止帧保真。[15]

**未核实 · 单一官方来源**　Android 文档明确，配置输出 Surface 时，`getOutputImage` 返回空。先在 Mac 上离线解码同一段码流。如需读取设备端亮度平面，尝试不配置输出 Surface 的解码方式，保留行跨度和裁剪信息。两种配置的结果是否一致仍待实测。[13]

**已核验 · 高可信**　TigerVNC 和 Xpra 有延后修复稳定区域的先例。Xpra 也有跳过补图或降级为近无损的情形。只有确认编码损失后，才值得试验“滚动时传视频，滚动停止后补发一次无损灰阶图”。这项建议没有 NoteP 性能或无闪烁保证。[14][19]

## 墨水屏与阅读器 / Panel

**已核验 · 高可信**　残影与灰阶纹理可以并存。电泳屏研究会从棋盘格切到白页观察残留。空间半色调则用邻近亮暗点表示中间灰，边缘可能呈点状。某些算法还会利用前一幅图，因此“痕迹随前页移动”只能说明存在历史依赖，无法单独证明是面板故障。[21][24][25][26][27]

**未核实 · 低可信**　文石 SDK 的 `UpdateMode` 将 GU 和 REGAL 列为 16 灰阶局刷，后者面向文字页，GC 为全刷。另一项设置 `UpdateOption.REGAL` 提示深色背景可能轻闪。E Ink 对 REGAL 的描述也仅支持降低全刷需求。不能据此保证 Note Plus 第三方视频图层无闪烁。[22][28]

**未核实 · 低可信**　Note 系列历史记录提及 NeoReader 的深度刷新和应用刷新管理，未公开字形栅格化或专用视频波形。KOReader 有其他机型的系统刷新与翻页时序不一致报告，只能提示记录系统和应用两层策略，不能外推到 Note Plus。[23][29]

## 如何定位 / Diagnostic sequence

**待实测**　先定位同一笔画第一次变化的位置。建议固定一页有矢量小字、扫描小字、黑白细线和空白边栏的 PDF。再准备一张已知像素的灰阶图，避免把不同阅读器的排版差异误认为传输损失。[1][4][11][21]

| 顺序 | 只改变这一项 | 判断与行动 |
|---|---|---|
| A · 采集 | 固定字形、缩放与位置，比较含单像素黑白条纹的源图、采集原帧和编码输入。逐像素查看，关闭指针 | 如果细线在编码前就变宽、变窄或发生灰阶变化，检查采集区域、裁剪和缩放设置。若仅某阅读器内的小字异常，单独核对其渲染。[1][2][4] |
| B · 编码 | 保留可独立解码的完整滚动至静止片段，按显示时间戳取同一帧 | 统一亮度范围、色彩转换、裁剪和行跨度。沿同一条线提取横跨笔画的亮度值，检查断线与浅色光晕。若只能取 RGB 输入，差异同时包含颜色转换，不可全算给编码器。[11][12][13][16] |
| C · 送显 | 对照独立解码结果、设备侧可取得的数字画面和固定曝光的实体屏局部照片。用截图时注明取样点并确认包含视频层 | 截图已变差时先排查设备解码和合成。若截图清晰但实屏仍有纹理，检查截图之后的显示处理。用实屏照片评估残影。[13][21][24] |
| D · 前页依赖 | 前页黑块分别放在左侧和右侧，随后切入像素完全相同的目标页，交替重复。保持模式、曝光、距离和等待时间一致 | 先确认目标帧数字像素相同。若留白上的印迹随黑块换边，支持历史依赖。若只贴着当前字边，回查灰阶与半色调。两种情况可同时发生。[21][24][26][27] |

## 技术决策 / Recommendations

- **优先做离线对照，依据强。** 下一份诊断规格先定义同一帧的采集图、码流、解码图和裁片坐标。只用合成测试页。先做 A、B，暂不改变面板刷新策略。[1][11][12]
- **有条件采用无损静帧，移植效果待实测。** 若 B 确认亮度细节损失，先逐像素确认无损图能还原源灰阶，再与视频解码帧比较。只有无损图的字缘明显更清晰时才做最小原型。首选整页一次提交，附页面代号，恢复滚动即丢弃旧图。记录传输字节数、等待时间、旧图是否覆盖新页面、是否出现闪烁，以及字缘是否更清晰。只有整页代价不可接受时再考虑分块。[14][19]
- **显示层证据不足，保留不追加刷新的对照。** 若 C、D 指向显示端，先记下应用和系统刷新设置。先确认实机支持并能作用于目标图层，再固定当前位图和前页，每次只改变阅读模式或单次 REGAL 请求中的一项。若出现可见闪烁且字缘无改善，就停止该路径。[22][23][29]

## 未决问题 / Open questions

- **未核实**　NeoReader 是否有第三方应用无法使用的字形处理？要找对应固件的厂商资料。用同一张位图比较时，只能判断两条显示路径有无差异。[23]
- **待实测**　目标硬解器能否输出可读的亮度平面？如不支持，报告离线结果时注明无法单独分离设备解码与合成。[13]
- **待实测**　无损静帧或 REGAL 能否在不增加可见闪烁的条件下改善真实屏幕？以同一裁片的照片及读者评价决定，不根据刷新调用成功或码率推断。[14][15][22]

## 来源 / Sources

日期为发布、文档更新或注明的代码快照日期。

| 编号 | 支持内容 | 发布者与链接 | 发布或更新 | 访问 | 证据范围 |
|---|---|---|---|---|---|
| [1] | 整屏按像素尺寸配置，光标单设 | [OBS Project](https://github.com/obsproject/obs-studio/blob/2c85e9212c713b56d2aaff2817595beb55c60c41/plugins/mac-capture/mac-sck-video-capture.m#L95-L202) | 2026-12-12 快照 | 2026-12-15 | 高 |
| [2] | 内容缩放与像素密度，单窗口 | [Apple WWDC22](https://developer.apple.com/videos/play/wwdc2022/10155/) | 2022 | 2026-12-15 | 历史 |
| [3] | 点和像素的关系 | [Apple](https://developer.apple.com/documentation/screencapturekit/sccontentfilter/pointpixelscale?language=objc) | 未标 | 2026-12-15 | 原始文档 |
| [4] | 视图抗锯齿与图像插值 | [Apple PDFKit](https://developer.apple.com/documentation/pdfkit/graphics-properties) | 未标 | 2026-12-15 | 低，单源 |
| [5] | 输出与光标分开设置 | [scap / BetterCapture](https://github.com/baojiachen0214/scap/blob/531ae37cf80ba76f2ca72c0ae6d6fc646064b87d/BetterCapture/Service/CaptureEngine.swift#L192-L214) | 2026-03-14 快照 | 2026-12-15 | 高 |
| [11] | RGB 到 YUV，中性灰推导 | [Microsoft](https://learn.microsoft.com/en-us/windows/win32/medfound/recommended-8-bit-yuv-formats-for-video-rendering) | 2025-06-25 更新 | 2026-12-15 | 高 |
| [12] | 亮度量化参数与采样结构 | [ITU-T H.264](https://www.itu.int/rec/dologin_pub.asp?id=T-REC-H.264-202108-S%21%21PDF-E&lang=f&type=items) | 2021-08 | 2026-12-15 | 历史 |
| [13] | 输出 Surface 及图像访问限制 | [Android Developers](https://developer.android.com/reference/android/media/MediaCodec) | 2026-12-04 更新 | 2026-12-15 | 中，单源 |
| [14] | 稳定区域无损更新调度 | [TigerVNC](https://github.com/TigerVNC/tigervnc/blob/79a35c58fb0240c87ba7cca8815659526040cb9d/common/rfb/EncodeManager.cxx#L319-L340) | 2026-12-14 快照 | 2026-12-15 | 高 |
| [15] | 平均码率约束 | [Apple VideoToolbox](https://developer.apple.com/documentation/videotoolbox/kvtcompressionpropertykey_averagebitrate) | 未标 | 2026-12-15 | 低，单源 |
| [16] | 转换系数 | [Linux V4L2](https://docs.kernel.org/userspace-api/media/v4l/colorspaces-details.html) | 未标 | 2026-12-15 | 机理旁证 |
| [17] | NV12 平面采样 | [Linux V4L2](https://docs.kernel.org/userspace-api/media/v4l/pixfmt-yuv-planar.html#nv12-nv21-nv12m-and-nv21m) | 未标 | 2026-12-15 | 机理旁证 |
| [18] | 编码器量化路径 | [x264](https://github.com/mirror/x264/blob/master/encoder/macroblock.c#L125-L196) | 未标 | 2026-12-15 | 机理旁证 |
| [19] | 自动补图与例外 | [Xpra](https://xpra-org.github.io/xpra/Subsystems/Encoding.html#auto-refresh) | 未标 | 2026-12-15 | 实现旁证 |
| [21] | 残留和抖色机理，非设备测试 | [E Ink / USPTO](https://patents.google.com/patent/US20260301703A1/en) | 2026-10-01 | 2026-12-15 | 机制旁证 |
| [22] | GU、REGAL、GC 及闪烁警示 | [Onyx International](https://github.com/onyx-intl/OnyxAndroidDemo/blob/4dfdcd76d3283bee532e6d4c1ee0887626a7fb96/doc/EPD-Update-Mode.md) | 2023-04-27 | 2026-12-15 | 低，设备适用性 |
| [23] | Note 系列旧版说明 | [BOOX](https://downloads.boox.com/download/note) | 未标 | 2026-12-15 | 低，历史 |
| [24] | 图 13 前后页转换实验 | [Micromachines](https://www.mdpi.com/2072-666x/15/9/1076) | 2024-08-26 | 2026-12-15 | 历史实验 |
| [25] | 不同转换方向的残留，三色屏 | [Micromachines](https://www.mdpi.com/2072-666X/16/4/420) | 2025-03-31 | 2026-12-15 | 高，仅原理 |
| [26] | 二值电泳屏半色调 | [Applied Optics](https://pubmed.ncbi.nlm.nih.gov/32225289/) | 2020-01-01 | 2026-12-15 | 历史实验 |
| [27] | 灰阶量化与历史相关转换误差 | [USPTO](https://patents.google.com/patent/US8130192B2/en) | 2012-03-06 | 2026-12-15 | 历史方案 |
| [28] | REGAL 减少整页刷新 | [E Ink](https://www.eink.com/news/detail/e-ink-introduces-carta-the-next-generation-of-electronic-ink-display-technology) | 2013-09-04 | 2026-12-15 | 厂商历史说明 |
| [29] | Leaf2 刷新时序个案 | [KOReader 社区](https://github.com/koreader/koreader/issues/11911) | 2024-05-27 | 2026-12-15 | 低，跨机型 |

## 复查时间 / Staleness

按文档月份计算，兼容性窗口 1 个月，技术模式 24 个月。窗口用于提醒复核，不表示既有数学关系已失效。

- **现在复核**　最早到期的是文石模式适用性 [22]（2023-05-01），其次是旧版 AVC 资料 [12]（2023-08-01）。以上仅作机制参考。未标日期的 [4][15][23] 无法计算期限，采用前核对当前工具链与固件。
- **下次复查**　2027-01-01 核对 Android 输出限制 [13]，2027-06-01 核对灰阶转换 [11]。2028-10-01 复查残留与抖色资料 [21]，2028-12-01 复查采集与补图实现 [1][14]。
