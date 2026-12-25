import Foundation

/// The requests every AI service on the network shares.
enum AssistantHTTPService {
    /// A local model can take minutes to read a long file before its first word.
    private static let replyTimeout: TimeInterval = 600
    private static let listTimeout: TimeInterval = 15
    /// How a service answers a request it cannot accept as written.
    static let unsupportedStatuses: Set = [400, 404, 405, 422]

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = replyTimeout
        return URLSession(configuration: configuration)
    }()

    static func url(_ address: String, _ path: String) throws -> URL {
        let base = address.trimmingCharacters(in: .whitespaces).trimmingSuffix("/")
        guard let url = URL(string: base + path), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host()?.isEmpty == false else { throw AssistantError.badAddress }
        return url
    }

    static func get<Answer: Decodable>(
        _ url: URL, headers: [String: String], body: (any Encodable & Sendable)? = nil, as type: Answer.Type
    ) async throws -> Answer {
        var request = URLRequest(url: url, timeoutInterval: listTimeout)
        request.allHTTPHeaderFields = headers
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let (data, response) = try await session.data(for: request)
        try check(response, data)
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw AssistantError.refused("The answer from \(url.host() ?? "the server") was not one Syntax understands. Check the address.")
        }
    }

    /// Calls `receive` with each event of the reply until it answers false.
    static func stream<Event: Decodable>(
        _ url: URL, headers: [String: String], body: some Encodable, as type: Event.Type, receive: (Event) throws -> Bool
    ) async throws {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.allHTTPHeaderFields = headers
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let (bytes, response) = try await session.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            var data = Data()
            for try await byte in bytes.prefix(20_000) { data.append(byte) }
            return try check(response, data)
        }
        let decoder = JSONDecoder()
        for try await line in bytes.lines where line.hasPrefix("data:") {
            let data = Data(line.dropFirst(5).trimmingCharacters(in: .whitespaces).utf8)
            if let problem = problem(in: data) { throw AssistantError.refused(problem) }
            // The last line of some services is `[DONE]`, which is not JSON.
            guard let event = try? decoder.decode(type, from: data) else { continue }
            guard try receive(event) else { return }
        }
    }

    private static func check(_ response: URLResponse, _ data: Data) throws {
        guard let status = (response as? HTTPURLResponse)?.statusCode, status != 200 else { return }
        let host = response.url?.host() ?? "The server"
        let problem = problem(in: data) ?? "\(host) answered with error \(status)."
        // Some services answer a bad key as a bad request.
        let isAboutKey = status == 401 || status == 400 && problem.localizedCaseInsensitiveContains("api key")
        if isAboutKey { throw AssistantError.signedOut(problem) }
        throw unsupportedStatuses.contains(status) ? AssistantError.unsupported(problem) : AssistantError.refused(problem)
    }

    /// Each service words its errors in a shape of its own.
    private static func problem(in data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        guard let answer = object as? [String: Any] ?? (object as? [[String: Any]])?.first else { return nil }
        if let error = answer["error"] as? [String: Any] { return error["message"] as? String ?? "The service reported an error." }
        return answer["error"] as? String ?? answer["detail"] as? String
    }
}

private extension String {
    func trimmingSuffix(_ suffix: String) -> String {
        hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
    }
}
