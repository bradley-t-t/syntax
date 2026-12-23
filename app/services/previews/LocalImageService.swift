import UniformTypeIdentifiers
import WebKit

/// Serves pictures on this Mac to the preview, because WebKit lets the page read its own folder and nothing above it.
final class LocalImageService: NSObject, WKURLSchemeHandler {
    static let scheme = "syntax-image"
    private nonisolated static let byteLimit = 50_000_000
    private nonisolated static let chunkSize = 1_000_000

    private var reads: [ObjectIdentifier: Task<Void, Never>] = [:]

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        let id = ObjectIdentifier(urlSchemeTask)
        guard let url = urlSchemeTask.request.url,
              let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image)
        else {
            urlSchemeTask.didFailWithError(URLError(.unsupportedURL))
            return
        }
        reads[id] = Task { [weak self] in
            let data = await Self.contents(of: URL(filePath: url.path(percentEncoded: false)))
            // A stopped task must not be answered.
            guard !Task.isCancelled else { return }
            self?.reads[id] = nil
            guard let data else {
                urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
                return
            }
            urlSchemeTask.didReceive(URLResponse(
                url: url, mimeType: type.preferredMIMEType, expectedContentLength: data.count, textEncodingName: nil
            ))
            urlSchemeTask.didReceive(data)
            urlSchemeTask.didFinish()
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        reads.removeValue(forKey: ObjectIdentifier(urlSchemeTask))?.cancel()
    }

    deinit {
        for read in reads.values { read.cancel() }
    }

    /// Nil for anything but a regular file within the limit. Checks the open file, because the path can change under it.
    @concurrent
    private nonisolated static func contents(of file: URL) async -> Data? {
        // Without O_NONBLOCK, opening a named pipe waits for a writer.
        let descriptor = open(file.path(percentEncoded: false), O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var status = stat()
        guard fstat(descriptor, &status) == 0, status.st_mode & S_IFMT == S_IFREG, status.st_size <= byteLimit else { return nil }
        var data = Data()
        while !Task.isCancelled, let chunk = try? handle.read(upToCount: chunkSize), !chunk.isEmpty {
            data.append(chunk)
            guard data.count <= byteLimit else { return nil }
        }
        return data
    }
}
