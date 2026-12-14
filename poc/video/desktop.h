#pragma once
#include <CoreVideo/CoreVideo.h>

#include "sampling.h"

void startDesktop(void);
CVPixelBufferRef copyDesktopFrame(CVPixelBufferRef previous, enum Change *change);
void stopDesktop(void);

#include "touch.h"
bool canControl(void);
void checkControl(double now);
void cancelControl(void);
void control(Input input,double now);
void enableControlReporting(void);
