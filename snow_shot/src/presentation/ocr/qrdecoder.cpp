#include "qrdecoder.h"

#include <opencv2/core.hpp>
#include <opencv2/objdetect.hpp>
#include <opencv2/wechat_qrcode.hpp>

#include <exception>
#include <vector>

namespace snow_shot::qr {

struct Decoder {
    cv::wechat_qrcode::WeChatQRCode qr;
    cv::barcode::BarcodeDetector barcode;
};

Decoder* create(Bytes detectorConfig, Bytes detectorModel, Bytes srConfig, Bytes srModel,
                ReportError error) noexcept {
    const auto copy = [](Bytes bytes) { return std::vector<uchar>(bytes.begin(), bytes.end()); };
    try {
        return new Decoder{cv::wechat_qrcode::WeChatQRCode(copy(detectorConfig),
                                                           copy(detectorModel), copy(srConfig),
                                                           copy(srModel)),
                           {}};
    } catch (const std::exception& exception) {
        error(exception.what());
        return nullptr;
    }
}

void destroy(Decoder* decoder) noexcept {
    delete decoder;
}

bool decode(Decoder* decoder, const unsigned char* pixels, int width, int height,
            std::size_t stride, bool barcode, void* context, ReportCode report,
            ReportError error) noexcept {
    try {
        const cv::Mat view(height, width, CV_8UC1, const_cast<uchar*>(pixels), stride);
        std::vector<cv::Mat> points;
        std::vector<std::string> texts;
        if (barcode) {
            // A tight selection may have no margin for the region detector.
            const float w = static_cast<float>(width);
            const float h = static_cast<float>(height);
            const std::vector<cv::Point2f> region = {{0, h}, {0, 0}, {w, 0}, {w, h}};
            std::vector<std::string> types;
            decoder->barcode.decodeWithType(view, region, texts, types);
        } else {
            texts = decoder->qr.detectAndDecode(view, points);
        }
        for (std::size_t i = 0; i < texts.size(); ++i) {
            if (texts[i].empty())
                continue;
            const bool valid = i < points.size() && points[i].total() == 8 &&
                               points[i].type() == CV_32FC1 && points[i].isContinuous();
            report(context, texts[i], valid ? points[i].ptr<float>() : nullptr);
        }
        return true;
    } catch (const std::exception& exception) {
        error(exception.what());
        return false;
    }
}

} // namespace snow_shot::qr
