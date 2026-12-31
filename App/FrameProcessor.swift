import Foundation
import UIKit
import Vision

/// 一個 OCR 文字區塊（座標已換算成圖片像素座標，原點左上）。
struct TextBlock {
    let text: String
    let rect: CGRect
    let sourceLanguage: String   // "ja" / "ko" / "en"
}

/// OCR → 逐塊翻譯 → 原位覆蓋繪製。
final class FrameProcessor {

    /// 翻譯快取：key = "ja|原文"。畫面沒變的區塊不重複打 API。
    private var cache: [String: String] = [:]
    private let cacheLimit = 800

    // MARK: - OCR

    func recognizeText(in image: UIImage) async -> [TextBlock] {
        guard let cgImage = image.cgImage else { return [] }
        let size = CGSize(width: cgImage.width, height: cgImage.height)

        return await withCheckedContinuation { continuation in
            let box = ResumeBox(continuation: continuation)
            let resumeOnce: ([TextBlock]) -> Void = { blocks in
                box.resume(blocks)
            }
            let request = VNRecognizeTextRequest { request, _ in
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                var blocks: [TextBlock] = []
                for observation in observations {
                    guard let candidate = observation.topCandidates(1).first else { continue }
                    let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty, let language = Self.detectLanguage(text) else { continue }
                    // Vision boundingBox 為正規化座標、原點左下；換算成像素、原點左上。
                    let box = observation.boundingBox
                    let rect = CGRect(
                        x: box.minX * size.width,
                        y: (1 - box.maxY) * size.height,
                        width: box.width * size.width,
                        height: box.height * size.height
                    )
                    blocks.append(TextBlock(text: text, rect: rect, sourceLanguage: language))
                }
                resumeOnce(blocks)
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["ja-JP", "ko-KR", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    resumeOnce([])
                }
            }
        }
    }

    /// 以字元集偵測語言。純數字/符號回傳 nil（不翻譯、保留原文）。
    static func detectLanguage(_ text: String) -> String? {
        var hasKana = false, hasHangul = false, hasLatin = false, hasCJK = false
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x3040...0x30FF, 0x31F0...0x31FF: hasKana = true        // 平假名/片假名
            case 0xAC00...0xD7A3, 0x1100...0x11FF: hasHangul = true      // 諺文
            case 0x41...0x5A, 0x61...0x7A: hasLatin = true               // 英文字母
            case 0x4E00...0x9FFF: hasCJK = true                          // 漢字
            default: break
            }
        }
        if hasKana { return "ja" }
        if hasHangul { return "ko" }
        if hasLatin { return "en" }
        if hasCJK { return "ja" }   // Kakao T 日文介面的純漢字標籤（如「移動」）以日文翻譯
        return nil
    }

    // MARK: - 翻譯（MyMemory 免費 API，失敗保留原文）

    func translate(_ text: String, from source: String) async -> String {
        let key = "\(source)|\(text)"
        if let cached = cache[key] { return cached }

        var components = URLComponents(string: "https://api.mymemory.translated.net/get")!
        components.queryItems = [
            URLQueryItem(name: "q", value: text),
            URLQueryItem(name: "langpair", value: "\(source)|zh-TW")
        ]
        guard let url = components.url else { return text }

        var request = URLRequest(url: url)
        request.timeoutInterval = 6

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            struct Response: Decodable {
                struct Body: Decodable { let translatedText: String }
                let responseData: Body
            }
            let decoded = try JSONDecoder().decode(Response.self, from: data)
            var translated = decoded.responseData.translatedText
            // MyMemory 額度用完時會回傳警告字串，此時保留原文。
            if translated.uppercased().contains("MYMEMORY WARNING") {
                return text
            }
            translated = translated.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !translated.isEmpty else { return text }
            if cache.count >= cacheLimit { cache.removeAll() }
            cache[key] = translated
            return translated
        } catch {
            return text
        }
    }

    // MARK: - 原位覆蓋繪製

    /// 在原幀上以白色底蓋住原文框、相同位置以相近字級繪繁中譯文。
    func render(image: UIImage, blocks: [(block: TextBlock, translated: String)]) -> UIImage {
        let size = image.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { context in
            image.draw(in: CGRect(origin: .zero, size: size))
            let cg = context.cgContext

            for (block, translated) in blocks where translated != block.text {
                let rect = block.rect.insetBy(dx: -3, dy: -2)
                // 底色：取樣原文框左上角外側像素，失敗用白色。
                let bg = sampleColor(in: image, at: CGPoint(x: max(0, rect.minX - 4),
                                                            y: rect.midY)) ?? .white
                cg.setFillColor(bg.withAlphaComponent(0.95).cgColor)
                let path = UIBezierPath(roundedRect: rect, cornerRadius: min(6, rect.height / 3))
                path.fill()

                // 字級自動縮放塞進原框寬度。
                var fontSize = max(9, rect.height * 0.82)
                var font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
                while fontSize > 8,
                      (translated as NSString).size(withAttributes: [.font: font]).width > rect.width - 4 {
                    fontSize -= 1
                    font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
                }
                let textColor: UIColor = bg.isLight ? .black : .white
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: textColor
                ]
                let textSize = (translated as NSString).size(withAttributes: attrs)
                let origin = CGPoint(x: rect.minX + 2,
                                     y: rect.midY - textSize.height / 2)
                (translated as NSString).draw(at: origin, withAttributes: attrs)
            }
        }
    }

    /// 取樣單一像素顏色（用 1x1 bitmap context）。
    private func sampleColor(in image: UIImage, at point: CGPoint) -> UIColor? {
        guard let cgImage = image.cgImage,
              point.x >= 0, point.y >= 0,
              point.x < CGFloat(cgImage.width), point.y < CGFloat(cgImage.height),
              let cropped = cgImage.cropping(to: CGRect(x: point.x, y: point.y, width: 1, height: 1))
        else { return nil }

        var pixel: [UInt8] = [0, 0, 0, 0]
        guard let ctx = CGContext(data: &pixel, width: 1, height: 1,
                                  bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return UIColor(red: CGFloat(pixel[0]) / 255,
                       green: CGFloat(pixel[1]) / 255,
                       blue: CGFloat(pixel[2]) / 255,
                       alpha: 1)
    }
}

/// 保證 CheckedContinuation 只 resume 一次（Vision 回呼與 catch 可能競態）。
private final class ResumeBox {
    private var continuation: CheckedContinuation<[TextBlock], Never>?
    private let lock = NSLock()

    init(continuation: CheckedContinuation<[TextBlock], Never>) {
        self.continuation = continuation
    }

    func resume(_ blocks: [TextBlock]) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: blocks)
    }
}

private extension UIColor {
    var isLight: Bool {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return (0.299 * r + 0.587 * g + 0.114 * b) > 0.6
    }
}
