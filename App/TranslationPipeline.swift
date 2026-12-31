import Foundation
import UIKit

/// 輪詢 App Group 共享容器的新畫面幀 → OCR → 翻譯 → 原位覆蓋 → 送 PiP。
@MainActor
final class TranslationPipeline: ObservableObject {

    @Published var statusText = "尚未開始。先點「開始螢幕廣播」，再開浮窗。"
    @Published var lastTranslatedImage: UIImage?
    @Published var isRunning = false

    let pip = PiPController()
    private let processor = FrameProcessor()
    private var timer: Timer?
    private var lastFrameModified: Date?
    private var isProcessing = false

    func prepare() {
        pip.prepare()
        if SharedConfig.containerURL == nil {
            statusText = "警告：讀不到 App Group 共享容器，簽名可能未授權 App Group，廣播畫面將傳不進來。"
        }
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        statusText = "等待廣播畫面…請確認已開始螢幕廣播。"
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
    }

    func stop() {
        isRunning = false
        timer?.invalidate()
        timer = nil
        pip.stopPiP()
        statusText = "已停止。"
    }

    func startPiP() {
        // PiP 需要先有畫面幀才容易啟動；沒有翻譯幀時先送一張提示圖。
        if lastTranslatedImage == nil {
            pip.enqueue(image: Self.placeholderImage())
        }
        pip.startPiP()
    }

    private func poll() {
        guard !isProcessing,
              let url = SharedConfig.latestFrameURL,
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let modified = attrs[.modificationDate] as? Date,
              modified != lastFrameModified,
              let data = try? Data(contentsOf: url),
              let image = UIImage(data: data) else {
            return
        }
        lastFrameModified = modified
        isProcessing = true
        Task {
            let blocks = await processor.recognizeText(in: image)
            var pairs: [(block: TextBlock, translated: String)] = []
            for block in blocks {
                let translated = await processor.translate(block.text, from: block.sourceLanguage)
                pairs.append((block, translated))
            }
            let rendered = processor.render(image: image, blocks: pairs)
            lastTranslatedImage = rendered
            pip.enqueue(image: rendered)
            statusText = "翻譯中：本幀辨識 \(blocks.count) 個文字區塊。切到 Kakao T，浮窗會持續更新。"
            isProcessing = false
        }
    }

    private static func placeholderImage() -> UIImage {
        let size = CGSize(width: 720, height: 1280)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.systemBackground.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let text = "等待廣播畫面…\n請先開始螢幕廣播" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 36, weight: .semibold),
                .foregroundColor: UIColor.label
            ]
            let textSize = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: (size.width - textSize.width) / 2,
                                  y: (size.height - textSize.height) / 2),
                      withAttributes: attrs)
        }
    }
}
