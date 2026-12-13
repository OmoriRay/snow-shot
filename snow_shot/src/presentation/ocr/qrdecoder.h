#pragma once

#include <cstddef>
#include <span>
#include <string_view>

namespace snow_shot::qr {

// The decoder owns all OpenCV objects. Input buffers and callback views are
// borrowed only for the duration of the call, including across the Lite DLL.
struct Decoder;
using Bytes = std::span<const unsigned char>;
using ReportError = void (*)(const char*);
using ReportCode = void (*)(void*, std::string_view, const float* corners);

#ifdef snow_shot_qr_backend_EXPORTS
#define SNOW_QR_API __declspec(dllexport)
#else
#define SNOW_QR_API
#endif

SNOW_QR_API Decoder* create(Bytes detectorConfig, Bytes detectorModel, Bytes srConfig,
                            Bytes srModel, ReportError error) noexcept;
SNOW_QR_API void destroy(Decoder* decoder) noexcept;
SNOW_QR_API bool decode(Decoder* decoder, const unsigned char* pixels, int width, int height,
                        std::size_t stride, bool barcode, void* context, ReportCode report,
                        ReportError error) noexcept;

#undef SNOW_QR_API
} // namespace snow_shot::qr
