import Foundation

enum AssistantError: LocalizedError {
    case badAddress
    case refused(String)
    /// The service could not accept the request as Syntax wrote it.
    case unsupported(String)
    case unreachable(host: String)
    case missingProgram(String)
    case noModels
    /// The service knows no account or key of the user's, in its own words.
    case signedOut(String)

    var errorDescription: String? {
        switch self {
        case .badAddress: "That address is not valid. It should look like http://localhost:11434/v1."
        case .refused(let message), .unsupported(let message): message
        case .unreachable(let host): "Nothing answered at \(host). Check that it is running."
        case .missingProgram(let name): "The \(name) command was not found on this Mac."
        case .noModels: "The service answered, but it has no models to chat with."
        case .signedOut(let message): message
        }
    }
}
