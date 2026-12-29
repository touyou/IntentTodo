import AppIntents
import Foundation

/// Errors that can occur during Intent execution.
public enum IntentError: Error, LocalizedError, Sendable {
    /// A validation error occurred.
    case validation(LocalizedStringResource)

    /// The requested item was not found.
    case notFound(LocalizedStringResource)

    /// A general error occurred.
    case general(LocalizedStringResource)

    public var errorDescription: String? {
        switch self {
        case .validation(let message):
            return "Validation error: \(String(localized: message))"
        case .notFound(let message):
            return "Not found: \(String(localized: message))"
        case .general(let message):
            return String(localized: message)
        }
    }
}

// MARK: - CustomAppIntentErrorConvertible

/// Decides what Siri says, separately from `errorDescription`.
///
/// `errorDescription` carries a developer-facing prefix ("Validation error: …") that should
/// never be read aloud. Apple: "When you throw a conforming error from a method such as
/// `perform()` […] the framework reads the `appIntentError` property and uses it directly"
/// — so the throwing side never has to call `AppIntentError(wrapping:)` itself.
///
/// `.notFound` maps onto the predefined `entityNotFound`, which tells the system *what kind*
/// of failure it was rather than only what to say.
///
/// The message is handed over as the resource itself. Interpolating it (`"\(message)"`)
/// would make the key `%@`, and the message would stay in English.
extension IntentError: CustomAppIntentErrorConvertible {
    public var appIntentError: AppIntentError {
        switch self {
        case .validation(let message):
            AppIntentError(description: message)
        case .notFound(let message):
            AppIntentError(predefinedError: .Unrecoverable.entityNotFound, description: message)
        case .general(let message):
            AppIntentError(description: message)
        }
    }
}
