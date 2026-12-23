import CryptoKit
import Foundation

/// Tells whether a file still holds the same bytes, without keeping them.
struct ContentDigest: Equatable, Sendable {
    private let value: SHA256.Digest

    init(of data: Data) {
        value = SHA256.hash(data: data)
    }

    /// Reads the whole file.
    init?(of file: FileHandle) {
        guard (try? file.seek(toOffset: 0)) != nil, let data = try? file.readToEnd() ?? Data() else { return nil }
        self.init(of: data)
    }
}
