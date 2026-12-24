import Foundation

nonisolated enum UpdateError: LocalizedError, Equatable {
    case download(String)
    case damagedArchive
    case missingApplication
    case unexpectedApplication
    case invalidSignature

    var errorDescription: String? {
        switch self {
        case .download(let message):
            return "Download failed: \(message)"
        case .damagedArchive:
            return "The downloaded update is damaged."
        case .missingApplication:
            return "The downloaded update does not contain Beacon."
        case .unexpectedApplication:
            return "The downloaded update contains a different application or version."
        case .invalidSignature:
            return "The downloaded update has an invalid code signature."
        }
    }
}
