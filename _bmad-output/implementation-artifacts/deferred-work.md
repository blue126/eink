- source_spec: `spec-m2-5-notep-refresh.md`
  summary: 未验证 / medium — 检查高熵画面是否可能超过 Android 每帧 1 MiB 上限。
  evidence: 视频码率不是单帧上限。需记录高细节桌面关键帧及解码输入缓冲大小。
- source_spec: `spec-m2-5-notep-refresh.md`
  summary: 未验证 / medium — 持续落后一帧的解码器可能让最后补帧收不到回执。
  evidence: 现有 NoteP 试验能收齐回执，若有稳定滞后样本需区分最后内容帧与补帧，继续保留真实 ACK 计数。
