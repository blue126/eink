# 灰阶、量化与静止补图的独立复核

下列五份资料均于 2026-12-15 访问。按模式两年、兼容性一个月的窗口审查，未标日期的资料时效均为 unknown。仅据此判断原理和实现思路，设备兼容性待测。

## 1. 中性灰与彩边

**claim**　将 R′=G′=B′=g 分别代入 Linux 所列 601、709 公式，得 Y′=g，归一化 Cb=Cr=0。NV12 每个 2×2 像素块保留四个 Y′，共享一对 Cb、Cr。若色度在滤波覆盖区内恒定，且滤波保持常量，色度降采样本身不会抹去灰阶轮廓。彩色细线、子像素彩边或邻近彩色区域可能有变化的色度，无法据此排除影响。

- source [601 与 709 转换公式](https://docs.kernel.org/userspace-api/media/v4l/colorspaces-details.html) · publisher Linux Kernel · pub_date 未注明 · accessed 2026-12-15 · confidence 高 · class V4L2 规范与公式推导。
- source [NV12、NV21 布局和 4×4 样例](https://docs.kernel.org/userspace-api/media/v4l/pixfmt-yuv-planar.html#nv12-nv21-nv12m-and-nv21m) · publisher Linux Kernel · pub_date 未注明 · accessed 2026-12-15 · confidence 高 · class 像素格式规范。

**verdict**　有条件支持。归一化色差零对应中性值。还须单独核对编码所用范围、位深、舍入和缩放。判断依据为转换前像素，屏上呈灰色不足以证明输入中性。

## 2. 亮度量化

**claim**　x264 的有损帧内路径按平面选择量化表，以 QP 索引乘数和偏置。普通 4×4 批量量化函数逐项加偏置、乘系数再右移 16 位，丢弃低位，逆量化未必能恢复原值。色度另有 QP 参数。因此亮度系数可能损失，即使画面全灰。

- source [macroblock.c，125、163–184、854–869 行](https://github.com/mirror/x264/blob/master/encoder/macroblock.c#L125-L184) · publisher x264 项目，GitHub 镜像 · pub_date 未注明 · accessed 2026-12-15 · confidence 高 · class 编码器源码。
- source [quant.c，47–81 行](https://github.com/mirror/x264/blob/master/common/quant.c#L47-L81) · publisher x264 项目，GitHub 镜像 · pub_date 未注明 · accessed 2026-12-15 · confidence 高 · class 同一编码器的 C 实现。

**verdict**　支持机制。源码中也有无损分支，不能推断每个编码器、每个块都产生可见损失。两份源码属于同一项目，具体硬件的量化算法与损失幅度未核实。

## 3. 视频停止后补图

**claim**　Xpra 追踪有损区域，在视频区域停止更新后单独刷新。客户端需启用自动刷新并协商补图编码。文档明确列出例外，纯 `stream` 模式跳过无损补图，低质量且带宽紧张时可退到 80–99 的近无损质量。

- source [Encoding，stream 与 Auto-refresh](https://xpra-org.github.io/xpra/Subsystems/Encoding.html#auto-refresh) · publisher Xpra · pub_date 未注明 · accessed 2026-12-15 · confidence 高 · class 协议与参考实现文档。

**verdict**　支持动静切换的调度思路。自动补图不保证逐像素无损。该资料没有证明目标设备可无闪烁地切换，也没有提供适用的等待时长。

## Leads 与 gaps

建议用同尺寸灰阶字和带彩边字做对照，保留编码前 Y′、解码后 Y′ 和源 RGB。先对齐像素位置与范围，再比较字缘剖面。若发现稳定的编码损失，试验静止补图，用同一页源灰阶与客户端补图解码结果逐像素比对，记录补图完成时间、字节数、恢复滚动时的旧图覆盖与实屏闪烁。上述建议尚待实测。
