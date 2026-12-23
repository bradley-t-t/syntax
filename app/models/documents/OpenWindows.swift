import Foundation

/// What was open when the app last changed its windows. macOS saves that itself, but only some seconds later.
struct OpenWindows: Codable {
    /// One window with its tabs.
    struct Group: Codable {
        var folder: String?
        var files: [String]
        var selectedFile: String?
        var frame: String
    }

    private static let key = "openWindows"
    private static let reopeningKey = "isReopeningWindows"

    var groups: [Group]

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
        // Handed over at once, so it outlives a crash.
        CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
    }

    /// The windows left by a crash. Nil after a normal quit, or when the app also ended while opening them again.
    static func afterCrash() -> OpenWindows? {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: reopeningKey), let data = defaults.data(forKey: key) else {
            forget()
            return nil
        }
        defaults.set(true, forKey: reopeningKey)
        return try? JSONDecoder().decode(OpenWindows.self, from: data)
    }

    static func didReopen() {
        UserDefaults.standard.removeObject(forKey: reopeningKey)
    }

    static func forget() {
        didReopen()
        UserDefaults.standard.removeObject(forKey: key)
    }
}
