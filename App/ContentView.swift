import SwiftUI
import ReplayKit
import AVKit

/// 系統廣播啟動按鈕（RPSystemBroadcastPickerView）。
/// preferredExtension 指定本 App 的 Broadcast Extension，點下去直接跳系統廣播確認。
struct BroadcastPickerView: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 56, height: 56))
        picker.preferredExtension = SharedConfig.broadcastBundleID
        picker.showsMicrophoneButton = false
        // 讓按鈕圖示在深淺色背景都看得見。
        for subview in picker.subviews {
            if let button = subview as? UIButton {
                button.tintColor = .systemBlue
            }
        }
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}

/// PiP displayLayer 的內嵌預覽（PiP 啟動前先在這裡顯示翻譯畫面）。
struct PiPPreviewView: UIViewRepresentable {
    let layer: AVSampleBufferDisplayLayer

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.displayLayer = layer
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        var displayLayer: AVSampleBufferDisplayLayer? {
            didSet {
                oldValue?.removeFromSuperlayer()
                if let displayLayer { layer.addSublayer(displayLayer) }
                setNeedsLayout()
            }
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            displayLayer?.frame = bounds
        }
    }
}

struct ContentView: View {
    @StateObject private var pipeline = TranslationPipeline()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("浮窗會浮在其他 App 上面，即時顯示當前畫面＋繁體中文原位對齊翻譯。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    // 預覽
                    PiPPreviewView(layer: pipeline.pip.displayLayer)
                        .aspectRatio(9 / 16, contentMode: .fit)
                        .frame(maxHeight: 420)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .frame(maxWidth: .infinity)

                    Text(pipeline.statusText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    // 步驟 1：廣播
                    HStack(spacing: 14) {
                        BroadcastPickerView()
                            .frame(width: 56, height: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("步驟 1：開始螢幕廣播").font(.headline)
                            Text("點左邊圖示，選「浮窗翻譯」→ 開始廣播。")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }

                    // 步驟 2：浮窗
                    Button {
                        pipeline.start()
                        pipeline.startPiP()
                    } label: {
                        Label("步驟 2：開啟翻譯浮窗", systemImage: "pip.enter")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Button(role: .destructive) {
                        pipeline.stop()
                    } label: {
                        Label("停止浮窗", systemImage: "pip.exit")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("使用方式").font(.headline)
                        Text("1. 先開始螢幕廣播（步驟 1）。\n2. 開啟翻譯浮窗（步驟 2）。\n3. 切換到 Kakao T，浮窗會浮在上面即時翻譯；可拖曳、縮放，點浮窗可放大看。\n4. 用完回到這裡停止浮窗，並從控制中心或狀態列停止廣播。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text("注意：浮窗是方形（iOS PiP 限制）、約 1–2 秒延遲、廣播期間狀態列會顯示錄影指示。畫面只在本機 OCR，文字送 MyMemory 免費翻譯 API。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .navigationTitle("浮窗翻譯")
            .onAppear { pipeline.prepare() }
        }
    }
}
