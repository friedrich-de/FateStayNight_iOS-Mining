// Android has no Metal: the engine composes with krkr2's software renderer there
// (shiorikrkr_host.mm picks "software"). KiriKit's GPU paths ask the Metal compositor first
// and do the work on the CPU when it says the image is not its own, which on Android is
// always.
#include "render/shiori_metal_render.h"

namespace shiori::metal {

void flush() {}

bool rasterCopy(iTVPTexture2D *, iTVPTexture2D *, int, int, int, int, const int *) { return false; }

bool imageOp(iTVPTexture2D *, const ImageOp &) { return false; }

bool gaussianBlur(iTVPTexture2D *, int, int, int, int, const float *, int) { return false; }

double gpuWaitSeconds() { return 0; }

std::string profileReport(double) { return {}; }

bool encodeInto(iTVPTexture2D *, const std::function<bool(void *, size_t, void *)> &) { return false; }

bool presentFrame(iTVPTexture2D *, int, int, bool, PresentedFrame &) { return false; }

} // namespace shiori::metal
