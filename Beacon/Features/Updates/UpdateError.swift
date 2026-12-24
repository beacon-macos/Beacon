import Foundation

nonisolated enum UpdateError: LocalizedError, Equatable {
    case download(String)
    case tooLarge
    case missingReleaseSignature
    case invalidReleaseSignature
    case damagedArchive
    case missingApplication
    case unexpectedApplication
    case invalidSignature

    var errorDescription: String? {
        switch self {
        case .download(let message):
            return "Download failed: \(message)"
        case .tooLarge:
            return "The download is larger than expected."
        case .missingReleaseSignature:
            return "The release is not signed by Beacon’s developer."
        case .invalidReleaseSignature:
            return "The release signature is not valid, so the update may not come from Beacon’s developer."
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
