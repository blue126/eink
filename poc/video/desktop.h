#pragma once
#include <CoreVideo/CoreVideo.h>

#include "sampling.h"
#include "touch.h"

void startDesktop(bool localPointer);
TouchPoint desktopPointer(void);
CVPixelBufferRef copyDesktopFrame(CVPixelBufferRef previous, enum Change *change);
void stopDesktop(void);

bool canControl(void);
void checkControl(double now);
bool draggingSelection(void);
void cancelControl(void);
void control(Input input,double now);
void enableControlReporting(void);
