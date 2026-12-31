import Foundation

/// 主 App 與 Broadcast Extension 共用的設定。
/// App Group ID 必須與 project.yml 裡兩個 target 的 entitlement 一致。
enum SharedConfig {
    static let appGroupID = "group.com.floatingtranslate.app"
    static let broadcastBundleID = "com.floatingtranslate.app.broadcast"
    static let latestFrameFileName = "latest.jpg"

    /// App Group 共享容器。免費簽名若未正確授權 App Group，這裡會回傳 nil。
    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    static var latestFrameURL: URL? {
        containerURL?.appendingPathComponent(latestFrameFileName)
    }
}
