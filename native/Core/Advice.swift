import Foundation

public enum ShotLie: String, Codable, CaseIterable {
    case tee, fairway, rough, bunker, recovery
}

public struct CarryRange: Codable {
    public let clubID: String
    public let minimumYards: Int
    public let maximumYards: Int
}

public struct ShotObservation: Codable {
    public let clubID: String
    public let miss: String
    public let observedAt: Date
}

public struct WeatherEvidence: Codable {
    public let source: String
    public let fetchedAt: Date
    public let validAt: Date
    public let conditions: String

    public func age(at time: Date) -> TimeInterval { time.timeIntervalSince(fetchedAt) }
}

public struct PhotoMetadata: Codable {
    public let capturedAt: Date
    public let contentType: String
    public let sharedWithProvider: Bool
}

public struct AdviceInput: Codable {
    public let activeHole: Hole
    public let confirmedCarryYards: Int?
    public let lie: ShotLie?
    public let confirmedTarget: String?
    public let carryRanges: [CarryRange]
    public let misses: [ShotObservation]
    public let weather: WeatherEvidence?
    public let photo: PhotoMetadata?
}

public enum AdviceOutput: Codable, Equatable {
    case restricted
    case clarification(question: String, uncertainty: String)
    case recommendation(clubID: String, target: String, reason: String, uncertainty: String)

    public var spokenText: String {
        switch self {
        case .restricted: return "Live advice is off in restricted play."
        case let .clarification(question, uncertainty): return "\(question) \(uncertainty)"
        case let .recommendation(clubID, target, reason, uncertainty):
            return "\(clubID) toward \(target). \(reason) \(uncertainty)"
        }
    }
}

public protocol AdviceProvider {
    func advice(for input: AdviceInput) -> AdviceOutput
}

public struct AdviceService {
    private let provider: any AdviceProvider

    public init(provider: any AdviceProvider) { self.provider = provider }

    public func advice(for input: AdviceInput, restricted: Bool) -> AdviceOutput {
        guard !restricted else { return .restricted }
        return provider.advice(for: input)
    }
}

public struct SimulatedAdviceProvider: AdviceProvider {
    public init() {}

    public func advice(for input: AdviceInput) -> AdviceOutput {
        guard let yards = input.confirmedCarryYards, (1...500).contains(yards) else {
            return .clarification(question: "What carry do you need in yards?", uncertainty: "Hole yardage is separate from shot distance.")
        }
        guard let lie = input.lie else {
            return .clarification(question: "What is the lie?", uncertainty: "The lie affects expected carry.")
        }
        guard lie == .fairway || lie == .tee else {
            return .clarification(question: "Can you confirm a clear line and a carry range for this lie?", uncertainty: "This simulation covers tee and fairway lies.")
        }
        guard let target = input.confirmedTarget?.trimmingCharacters(in: .whitespacesAndNewlines),
              !target.isEmpty else {
            return .clarification(question: "Which target can you see and confirm is clear?", uncertainty: "The landing area is unknown.")
        }
        let matches = input.carryRanges.filter {
            (1...500).contains($0.minimumYards) && (1...500).contains($0.maximumYards)
            && $0.minimumYards <= yards && yards <= $0.maximumYards
        }
        guard let club = matches.first else {
            return .clarification(question: "Which club has a measured carry range covering \(yards) yards?", uncertainty: "Your entered carry data has no match.")
        }
        return .recommendation(clubID: club.clubID, target: target,
                               reason: "Your entered carry range covers \(yards) yards.",
                               uncertainty: "Conditions and misses are unmodeled.")
    }
}
