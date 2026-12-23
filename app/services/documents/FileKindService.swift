import Foundation

/// Tells text from other files by their first bytes, because names and types mislead: `.ts` is both TypeScript and video.
enum FileKindService {
    enum Kind {
        case folder, text, video, binary
    }

    private static let sampleSize = 8192

    static func kind(of url: URL) throws -> Kind {
        let file = url.resolvingSymlinksInPath()
        let values = try file.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
        if values.isDirectory == true { return .folder }
        guard values.isRegularFile == true else { return .binary }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        return kind(of: try handle.read(upToCount: sampleSize) ?? Data())
    }

    private static func kind(of sample: Data) -> Kind {
        // UTF-16 holds zero bytes but is text, and gets the clearer message about encodings.
        let isUTF16 = sample.starts(with: [0xFF, 0xFE]) || sample.starts(with: [0xFE, 0xFF])
        if isUTF16 || !sample.contains(0) { return .text }
        return isTransportStream(sample) ? .video : .binary
    }

    /// Packets start with 0x47 every 188 bytes, or every 192 after a 4 byte time code.
    private static func isTransportStream(_ sample: Data) -> Bool {
        [(0, 188), (4, 192)].contains { offset, stride in
            (0..<3).allSatisfy { packet in
                let index = offset + packet * stride
                return index < sample.count && sample[sample.startIndex + index] == 0x47
            }
        }
    }
}
