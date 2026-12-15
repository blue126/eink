# 灰阶细字与静止补帧

## 证据

1. **claim**　4:2:0 的两个色度平面各为亮度平面半宽、半高。代入微软给出的 8 位转换公式，若各像素 R=G=B，U、V 恒为 128。由此推断，严格中性的灰阶字缘没有随位置变化的色度信息可丢。先核对输入是否含彩边，另查亮度范围和采样尺寸。
   - source / publisher / pub_date　[H.264 表 6-1、图 6-1](https://www.itu.int/rec/dologin_pub.asp?id=T-REC-H.264-202108-S%21%21PDF-E&lang=f&type=items) · ITU-T · 2021-08 旧版；[8 位 RGB 转 YUV 公式](https://learn.microsoft.com/en-us/windows/win32/medfound/recommended-8-bit-yuv-formats-for-video-rendering) · Microsoft · 2002-04，正文修订 2008-11，页面更新 2025-06-25。
   - accessed 2026-12-15 · confidence 高，限所述条件 · class 标准、技术文档与公式推导。

2. **claim**　H.264 亮度有自身的量化参数，普通变换量化涉及舍入。因而即使色度恒定，仍须检验细笔画在编码后是否失真。材料未证明特定设备的锯齿由此产生。
   - source / publisher / pub_date　[H.264 式 7-37 的 mb_qp_delta 与 QP_Y](https://www.itu.int/rec/dologin_pub.asp?id=T-REC-H.264-202108-S%21%21PDF-E&lang=f&type=items#page=127) · ITU-T · 2021-08 旧版；[4×4 变换与量化](https://www.vcodex.com/h264avc-4x4-transform-and-quantization) · Vcodex · 未注明。
   - accessed 2026-12-15 · confidence 高，设备归因未验证 · class 标准与技术解释。

3. **claim**　VideoToolbox 的 AverageBitRate 是长期目标，单帧可以超出。该设置需要输入帧时间信息，编码器支持程度有差异。做码率对照时应记录帧时间、实测字节数和解码图像。
   - source / publisher / pub_date　[AverageBitRate](https://developer.apple.com/documentation/videotoolbox/kvtcompressionpropertykey_averagebitrate.md) · Apple · 未注明。
   - accessed 2026-12-15 · confidence 高，具体编码器响应未验证 · class API 文档。

4. **claim**　MediaCodec 的 getOutputImage 自 API 21 提供，配置输出 Surface 时返回 null。Surface 模式自动应用裁剪和缩放，默认缩放到适配。要查解码亮度，可另开无 Surface 的离线回放，用同一码流读取图像。
   - source / publisher / pub_date　[MediaCodec 的 Raw Video Buffers、getOutputImage 与 setVideoScalingMode](https://developer.android.com/reference/android/media/MediaCodec) · Google Android Developers · 首发未注明，更新 2026-12-04。
   - accessed 2026-12-15 · confidence 高，Android 6 目标硬解器的无 Surface 模式与两种路径一致性未验证 · class API 文档。

5. **claim**　TigerVNC 记录有损区域，定时排除近期变化的部分，对剩余区域按预算安排无损更新，发生新绘制时移除过期的待补区域。可借用此调度方法。
   - source / publisher / pub_date　[EncodeManager.cxx 第 319–337、551–601、656–665 行](https://github.com/TigerVNC/tigervnc/blob/79a35c58fb0240c87ba7cca8815659526040cb9d/common/rfb/EncodeManager.cxx#L319-L337) · TigerVNC · 提交日期未核实，以链接锁定源码。
   - accessed 2026-12-15 · confidence 高，移植效果未验证 · class 开源实现，时效未确认。

## Leads 与 gaps

建议先回放同一段滚动至停止的序列。按显示时间戳对齐同一字区，固定像素尺寸和显示范围，比较源图、实际编码输入 Y、独立解码 Y、设备离线解码 Y，并检查裁剪、行跨度和 Surface 可见尺寸。记录断笔、边缘灰阶剖面与差分图，再用相同翻页历史的实屏照片核对。若输入已失真先查采集缩放。若编码后首次恶化，再单独改变目标码率复测。若数字图像一致而屏上变差，优先查显示路径。

仅在编码损失明显时试验静止后发送一张无损灰阶图。保持最后一帧可见，按页面代号验收完整图，再一次提交。恢复滚动时丢弃旧图。若传输成本过高，再评估按变化区分块、合并提交。实测补图耗时、字节量、过期覆盖和闪烁。此方案尚无双来源设备性能或无闪烁证据，TigerVNC 仅支持调度思路。
