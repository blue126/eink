# Mac 端小字边缘定位

**建议先查编码前的原始像素。** 固定 PDF 页面、缩放和位置，关闭采集光标，先在 Mac 端保存无损帧。此轮可离线比较，无需触发面板刷新。以下证据说明应查哪些环节，尚未定位实机故障。

| ID | claim | source URL | publisher | pub_date | accessed | confidence | class |
|---|---|---|---|---|---|---|---|
| M1 | 过滤区域用屏幕点表示，pointPixelScale 把点换算为像素。 | [pointPixelScale](https://developer.apple.com/documentation/screencapturekit/sccontentfilter/pointpixelscale?language=objc) | Apple | 未标日期 | 2026-12-15 | 高 | 官方 API |
| M2 | scaleFactor 表示逻辑点与后备像素的比例。Apple 的单窗口示例中，contentRect 标出输出中有效内容，contentScale 表示为适配输出发生的缩放。二倍密度与采集时缩放是两个量。 | [WWDC22，约 9 分 38 秒起](https://developer.apple.com/videos/play/wwdc2022/10155/) | Apple | 2022，旧资料 | 2026-12-15 | 高，限示例语义 | 官方技术演示 |
| M3 | 采集分辨率、输出宽高、源和目标矩形、适配缩放均有独立设置。showsCursor 控制光标是否进入流。 | [SCStreamConfiguration](https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration) | Apple | 未标日期 | 2026-12-15 | 高 | 官方 API |
| M4 | OBS 的整屏路径按目标 displayID 取 CGDisplayModeGetPixelWidth/Height 设置流宽高，并单独设置光标可见性。 | [mac-sck-video-capture.m，95–202 行](https://github.com/obsproject/obs-studio/blob/2c85e9212c713b56d2aaff2817595beb55c60c41/plugins/mac-capture/mac-sck-video-capture.m#L95-L202) | OBS Project | 未核实，固定提交 | 2026-12-15 | 高，限该实现 | 开源源码 |
| M5 | PDFView 将视图抗锯齿和图像插值质量分列。shouldAntiAlias 已标记弃用，interpolationQuality 针对 PDF 内的图像。 | [PDFKit Graphics Properties](https://developer.apple.com/documentation/pdfkit/graphics-properties) | Apple | 未标日期 | 2026-12-15 | 高，限 PDFKit | 官方 API |

## leads · 可复现对照

1. 对同一屏幕核对过滤区域尺寸 × pointPixelScale、当前显示模式像素宽高、采集配置、实际帧尺寸和编码输入尺寸。另记每帧可用的 M2 字段。用单像素黑白条纹检查有效区域有无裁剪或重采样，避免只看外框尺寸。光标开关单独复测，排除指针覆盖。
2. 同屏并列矢量小字、扫描图和条纹。按原像素比较阅读器直接渲染、采集原帧、编码输入及同帧本地解码的同一区域。观察笔画边缘灰阶和断线首次变化的位置。条纹清晰且字边在源图已粗糙时，先换阅读器或调 PDF 缩放对照。若条纹也从采集起变形，先校正像素映射。若只在解码后恶化，再查编码。

## gaps · 边界

单窗口演示不能保证整屏虚拟显示器返回同样的附件。PDFKit 文档不能证明特定阅读器如何渲染。未验证具体系统版本、虚拟屏实际像素或面板观感。没有证据表明关闭抗锯齿、锐化或增加全刷能解决本例。
