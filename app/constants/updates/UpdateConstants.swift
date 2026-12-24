import Foundation

enum UpdateConstants {
    static let releases = URL(string: "https://github.com/bradley-t-t/syntax/releases")!
    static let pauseBetweenChecks = Duration.seconds(4 * 60 * 60)
    static let pauseBetweenAttempts = Duration.seconds(60)
    /// In seconds. How long nobody has touched the Mac before Syntax restarts by itself.
    static let idleTime = 300.0
    /// In seconds. After this long, a conversation no longer holds back a restart.
    static let patience = 3 * 24 * 60 * 60.0
}
