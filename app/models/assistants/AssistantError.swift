import Foundation

enum AssistantError: LocalizedError {
    case badAddress
    case refused(String)
    case unreachable(host: String)
    case missingProgram(String)
    case noModels
    case missingKey(String)

    var errorDescription: String? {
        switch self {
        case .badAddress: "That address is not valid. It should look like http://localhost:11434/v1."
        case .refused(let message): message
        case .unreachable(let host): "Nothing answered at \(host). Check that it is running."
        case .missingProgram(let name): "The \(name) command was not found on this Mac."
        case .noModels: "The service answered, but it has no models to chat with."
        case .missingKey(let name): "The API key for \(name) is missing. Add it again in Settings."
        }
    }
}
