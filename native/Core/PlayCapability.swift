import Foundation

public enum PlayCapability: String, Codable {
    case coaching
    case restricted

    static let watchContextKey = "playCapability"

    public var allowsLiveAdvice: Bool { self == .coaching }
}
