import Foundation

/// Keeps the API keys in the user's login keychain, one for each service.
/// macOS ties what an app stores itself to that exact build, and would ask for a password after each update. Its own tool stays the same.
enum AssistantKeychainService {
    private static let service = "com.taylorurl.Syntax.assistant"
    private static let failure = AssistantError.refused("The key could not be saved in the keychain.")

    static func key(for id: String) -> String? {
        guard let output = run(["find-generic-password", "-s", service, "-a", id, "-w"]), !output.isEmpty else { return nil }
        return output
    }

    /// An empty key removes the one stored.
    static func store(_ key: String, for id: String) throws {
        if key.isEmpty {
            _ = run(["delete-generic-password", "-s", service, "-a", id])
        } else {
            // Given as input, because every program on the Mac can read the arguments of another. In hex, nothing in it needs quoting.
            let hex = key.utf8.map { String(format: "%02x", $0) }.joined()
            _ = run(["-i"], input: "add-generic-password -U -s \(service) -a \(id) -l \"Syntax AI key (\(id))\" -X \(hex)\n")
        }
        guard self.key(for: id) ?? "" == key else { throw failure }
    }

    /// Nil when the tool reports a failure.
    private static func run(_ arguments: [String], input: String = "") -> String? {
        let tool = Process()
        let (toTool, fromTool) = (Pipe(), Pipe())
        tool.executableURL = URL(filePath: "/usr/bin/security")
        tool.arguments = arguments
        tool.standardInput = toTool
        tool.standardOutput = fromTool
        tool.standardError = FileHandle.nullDevice
        guard (try? tool.run()) != nil else { return nil }
        // The tool may end before it has read everything.
        _ = fcntl(toTool.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try? toTool.fileHandleForWriting.write(contentsOf: Data(input.utf8))
        try? toTool.fileHandleForWriting.close()
        let output = (try? fromTool.fileHandleForReading.readToEnd()) ?? Data()
        tool.waitUntilExit()
        guard tool.terminationStatus == 0 else { return nil }
        return String(decoding: output, as: UTF8.self).trimmingCharacters(in: .newlines)
    }
}
