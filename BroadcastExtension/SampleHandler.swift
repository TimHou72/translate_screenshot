import ReplayKit
import CoreImage
import UIKit

/// 螢幕廣播上傳擴充：節流擷取畫面幀，縮放後寫入 App Group 共享容器，
/// 主 App 再輪詢讀取做 OCR + 翻譯 + 原位覆蓋。
final class SampleHandler: RPBroadcastSampleHandler {

    /// 節流間隔（秒）。太密會讓 OCR/翻譯跟不上，太疏畫面更新慢。
    private let frameInterval: TimeInterval = 0.9
    /// 寫入的畫面寬度（px）。720 對手機介面文字 OCR 足夠，又不會太耗電。
    private let targetWidth: CGFloat = 720

    private var lastFrameTime: TimeInterval = 0
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        lastFrameTime = 0
    }

    override func broadcastFinished() {
        // 不清掉最後一幀，讓主 App 還能顯示最後畫面。
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer,
                                      with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }

        let now = CACurrentMediaTime()
        guard now - lastFrameTime >= frameInterval else { return }
        lastFrameTime = now

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)

        // 縮放至寬約 720px（不放大）。
        let scale = min(1.0, targetWidth / ciImage.extent.width)
        let scaled = scale < 1.0
            ? ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            : ciImage

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let jpeg = ciContext.jpegRepresentation(of: scaled,
                                                      colorSpace: colorSpace,
                                                      options: [:]),
              let url = SharedConfig.latestFrameURL else {
            return
        }

        // 原子寫入：先寫暫存檔再 rename，避免主 App 讀到寫一半的檔案。
        // Data.write(.atomic) 內部即是此做法。
        try? jpeg.write(to: url, options: [.atomic])
    }
}
