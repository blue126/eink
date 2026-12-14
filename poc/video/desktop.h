#pragma once
#include <CoreVideo/CoreVideo.h>

void startDesktop(void);
CVPixelBufferRef copyDesktopFrame(void);
void stopDesktop(void);
