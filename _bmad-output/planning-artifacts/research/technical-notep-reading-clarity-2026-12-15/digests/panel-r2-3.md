# Note Plus 残影、抖动与 REGAL 复核

| ID | claim | source URL | publisher | pub_date | accessed | confidence | class |
|---|---|---|---|---|---|---|---|
| PV1 | §3.6.2 图 13 比较了从照片换到文字、从棋盘格换到白页的效果。前图残留随驱动波形变化。 | [Low-Power Driving Waveform Design](https://www.mdpi.com/2072-666x/15/9/1076) | MDPI · Micromachines | 2024-08-26 | 2026-12-15 | 高，限实验 | 原始研究，超过两年 |
| PV2 | 研究者在三色电泳屏上比较黑转白、白转黑等不同方向的残影，并针对黑红粒子混色调整波形。 | [A New Waveform to Solve the Ghosting of BWR EPD](https://www.mdpi.com/2072-666X/16/4/420) | MDPI · Micromachines | 2025-03-31 | 2026-12-15 | 高，限实验 | 原始研究，三色屏 |
| PV3 | Qin 等用数字半色调在 1 位电泳屏上表示多种色调，实验比较了二值搜索与误差扩散。 | [Digital halftoning method，PubMed 摘要](https://pubmed.ncbi.nlm.nih.gov/32225289/) | Applied Optics | 2020-01-01 | 2026-12-15 | 高，限摘要 | 原始研究，超过两年 |
| PV4 | 黑、白两种起点转到同一浅灰可产生明度差。图 5、6 的方案区分灰阶量化误差与显示转换误差，半色调算法还能利用前图像素。 | [US8130192B2](https://patents.google.com/patent/US8130192B2/en) | USPTO | 2012-03-06 | 2026-12-15 | 中高，限所述方案 | 授权专利，超过两年 |
| PV5 | E Ink 在 Carta 发布时称 Regal 波形可减少翻页中整页刷新的需要。 | [E Ink Introduces Carta](https://www.eink.com/news/detail/e-ink-introduces-carta-the-next-generation-of-electronic-ink-display-technology) | E Ink Holdings | 2013-09-04 | 2026-12-15 | 高，限厂商描述 | 厂商公告，超过两年 |

## 复核结论与验证线索

**P3 的机理获得支持，归因有条件。** PV1、PV2 支持按前后图转换观察残影，PV3、PV4 支持区分半色调与显示转换误差。PV4 还举出会利用历史的半色调方案。印迹跟随前页说明输出依赖历史，单凭照片不能定位到面板。固定点纹也不足以判定是哪一层做了抖动。快速模式可用灰阶数仍需查具体实现。

建议在前页黑块左右互换后，分别切到同一白页和同一浅灰页，重复拍摄并对照相同区域的亮度差。依据 PV1、PV4，每组先核对送显前目标帧像素是否相同。若目标帧已带前页轮廓，先定位上游差异。若目标帧一致而实屏印迹跟随黑块移动，可将排查范围缩到取样点之后。

**P2 仅获用途层面的旁证。** 独立于 Onyx 的 PV5 支持阅读时减少整页刷新。未找到近一个月直接证明 Note Plus 固件支持 REGAL、对应 16 灰阶局刷或可从第三方应用调用的独立材料。实机应分别核对模式可选性、实际生效范围和闪烁表现。历史资料仅作原理参考，三色屏实验数据不外推到 Note Plus。
