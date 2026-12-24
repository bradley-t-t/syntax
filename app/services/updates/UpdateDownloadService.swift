import Foundation
import Security

/// Finds, downloads and checks a newer version, and puts it in the place of the one that is running.
enum UpdateDownloadService {
    static let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    /// What macOS demands of a later version for it to count as this same app. A copy built from source has no certificate, so
    /// nothing could meet it, and that copy never updates.
    nonisolated(unsafe) static let requirement: SecRequirement? = {
        var code: SecCode?
        var copy: SecStaticCode?
        var info: CFDictionary?
        var requirement: SecRequirement?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &copy) == errSecSuccess, let copy,
              SecCodeCopySigningInformation(copy, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let certificates = (info as? [CFString: Any])?[kSecCodeInfoCertificates] as? [SecCertificate], !certificates.isEmpty,
              SecCodeCopyDesignatedRequirement(copy, [], &requirement) == errSecSuccess else { return nil }
        return requirement
    }()

    /// The newest release. Its page is the one that `latest` leads to.
    @concurrent
    static func latestVersion() async throws -> String {
        var request = URLRequest(url: UpdateConstants.releases.appending(path: "latest"), cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "HEAD"
        guard let (_, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
              let tag = response.url?.lastPathComponent, tag.wholeMatch(of: /v\d+(\.\d+)+/) != nil else { throw UpdateError.noAnswer }
        return String(tag.dropFirst())
    }

    static func isNewer(_ version: String, than other: String) -> Bool {
        version.compare(other, options: .numeric) == .orderedDescending
    }

    /// Returns the checked app, in a folder of its own on the same disk as this one.
    @concurrent
    static func download(_ version: String) async throws -> URL {
        let current = Bundle.main.bundleURL
        let files = FileManager.default
        guard files.isWritableFile(atPath: current.path), files.isWritableFile(atPath: current.deletingLastPathComponent().path) else {
            throw UpdateError.cannotReplace
        }
        let address = UpdateConstants.releases.appending(path: "download/v\(version)/Syntax-\(version).zip")
        guard let (archive, response) = try? await URLSession.shared.download(from: address) else { throw UpdateError.noAnswer }
        defer { try? files.removeItem(at: archive) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.damaged }
        guard let folder = try? files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: current, create: true) else {
            throw UpdateError.cannotReplace
        }
        do {
            let unpacking = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", archive.path, folder.path])
            unpacking.waitUntilExit()
            let app = folder.appending(path: "Syntax.app", directoryHint: .isDirectory)
            guard unpacking.terminationStatus == 0 else { throw UpdateError.damaged }
            try check(app, isVersion: version)
            return app
        } catch {
            try? files.removeItem(at: folder)
            throw error
        }
    }

    private static func check(_ app: URL, isVersion version: String) throws {
        var code: SecStaticCode?
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        guard let requirement, SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess else { throw UpdateError.wrongSignature }
        // Read only now that the signature vouches for it. An older version offered as a new one stops here.
        let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))
        guard info?["CFBundleShortVersionString"] as? String == version, isNewer(version, than: currentVersion) else { throw UpdateError.damaged }
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let needed = info?["LSMinimumSystemVersion"] as? String ?? "0"
        guard !isNewer(needed, than: "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)") else {
            throw UpdateError.needsNewerSystem(needed)
        }
    }

    /// The two apps trade places in one step, so there is a whole app at every moment.
    static func install(_ app: URL) throws {
        let current = Bundle.main.bundleURL
        guard renamex_np(app.path, current.path, UInt32(RENAME_SWAP)) == 0 else { throw UpdateError.cannotReplace }
        LSRegisterURL(current as CFURL, true)
    }

    /// Opens the app again once this process has ended, without bringing it to the front.
    static func reopenAfterQuitting() throws {
        // macOS can refuse to open an app in the moment after it quit.
        let script = "/usr/bin/caffeinate -w \"$1\"; for try in 1 2 3 4 5 6 7 8 9 10; do /usr/bin/open -g \"$2\" && exit; sleep 1; done"
        try Process.run(
            URL(filePath: "/bin/sh"), arguments: ["-c", script, "sh", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundleURL.path]
        )
    }
}
