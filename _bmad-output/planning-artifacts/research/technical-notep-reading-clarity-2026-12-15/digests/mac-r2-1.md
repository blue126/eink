# Mac 采集映射独立复核

**判定：支持分项核对。** 结合首轮 M1–M4 和下列 V1–V3，显示区域的点数及后备像素、流输出尺寸与光标叠加需要分别记录。设置输出尺寸不能证明有效区域逐像素对应。是否重采样、是否影响文字仍需帧对照。

| ID | claim | source URL | publisher | pub_date | accessed | confidence | class |
|---|---|---|---|---|---|---|---|
| V1 | M4 的 SHA 于 UTC 2026-12-12 00:16:00 提交，作者日期为 UTC 2026-10-20。改动涉及 FLV 帧率，日期只适用于仓库快照。 | [GitHub 提交元数据](https://api.github.com/repos/obsproject/obs-studio/commits/2c85e9212c713b56d2aaff2817595beb55c60c41) | OBS Project / GitHub | 2026-12-12 UTC | 2026-12-15 | 高 | 一手提交记录 |
| V2 | scap 文档用逻辑点乘 pointPixelScale 估算 Retina 采集所需像素，另列流输出宽高、适配缩放与光标选项。 | [配置文档](https://github.com/baojiachen0214/scap/blob/531ae37cf80ba76f2ca72c0ae6d6fc646064b87d/docs/screen-capture-kit/CONFIGURATION.md) | baojiachen0214 / scap | 2026-03-14，导入快照 | 2026-12-15 | 中 | 项目实践文档 |
| V3 | 代码从传入的 contentSize 设置宽高，可另设以点表示的 sourceRect，光标取自 showCursor。 | [CaptureEngine.swift 第 192–214 行](https://github.com/baojiachen0214/scap/blob/531ae37cf80ba76f2ca72c0ae6d6fc646064b87d/BetterCapture/Service/CaptureEngine.swift#L192-L214) | baojiachen0214 / scap，源自 BetterCapture | 2026-03-14，导入快照 | 2026-12-15 | 高，限代码路径 | 一手实现 |

## leads / gaps

V2 与 V3 同源，构成独立于 Apple、OBS 的一组证据。V3 接受外部尺寸，不能证明调用者总按 V2 换算。M2 的 2022 年单窗口示例已过实践时限，V2 也未证明整屏下 scalesToFit 可阻止缩放。V2、V3 在两年内，超出一个月兼容性窗口。V1 不能验证系统兼容性。

建议固定页面和光标位置，比较源图与编码前采集帧中同一区域的单像素条纹，记录有效区域和实际帧大小。单独切换光标，比较指针覆盖区内外差异。未验证目标设备或实际系统表现。
