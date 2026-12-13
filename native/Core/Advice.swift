import Foundation

public enum ShotLie: String, Codable, CaseIterable {
    case tee, fairway, rough, bunker, recovery
}

public struct Club: Codable, Equatable, Identifiable {
    public let id: String
    public let name: String
}

public struct CarryRange: Codable, Equatable {
    public let clubID: String
    public let minimumYards: Int
    public let maximumYards: Int
}

public struct Bag: Codable, Equatable {
    public private(set) var clubs: [Club] = []
    public private(set) var carryRanges: [CarryRange] = []

    mutating func recordCarry(clubName: String, minimum: Int, maximum: Int) throws {
        let name = clubName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 40, (1...500).contains(minimum),
              (minimum...500).contains(maximum) else {
            throw RoundError.invalidCarry
        }
        let club = clubs.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
            ?? Club(id: UUID().uuidString, name: name)
        if !clubs.contains(club) { clubs.append(club) }
        carryRanges.removeAll { $0.clubID == club.id }
        carryRanges.append(CarryRange(clubID: club.id, minimumYards: minimum, maximumYards: maximum))
    }

    mutating func removeClub(_ clubID: String) {
        clubs.removeAll { $0.id == clubID }
        carryRanges.removeAll { $0.clubID == clubID }
    }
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
    public let clubs: [Club]
    public let carryRanges: [CarryRange]
    public let misses: [ShotObservation]
    public let weather: WeatherEvidence?
    public let photo: PhotoMetadata?
}

public enum AdviceOutput: Codable, Equatable {
    case restricted
    case clarification(question: String, uncertainty: String)
    case recommendation(club: Club, target: String, reason: String, uncertainty: String)

    public var spokenText: String {
        switch self {
        case .restricted: return "Live advice is off in restricted play."
        case let .clarification(question, uncertainty): return "\(question) \(uncertainty)"
        case let .recommendation(club, target, reason, uncertainty):
            return "\(club.name) toward \(target). \(reason) \(uncertainty)"
        }
    }
}

public protocol AdviceProvider {
    func advice(for input: AdviceInput) -> AdviceOutput
}

public struct AdviceService {
    private let provider: any AdviceProvider

    public init(provider: any AdviceProvider) { self.provider = provider }

    public func advice(for input: AdviceInput, capability: PlayCapability) -> AdviceOutput {
        guard capability.allowsLiveAdvice else { return .restricted }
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
        let matches = input.carryRanges.filter { range in
            (1...500).contains(range.minimumYards) && (1...500).contains(range.maximumYards)
            && range.minimumYards <= yards && yards <= range.maximumYards
            && input.clubs.contains { $0.id == range.clubID }
        }.sorted { first, second in
            let firstDelta = abs(first.minimumYards + first.maximumYards - yards * 2)
            let secondDelta = abs(second.minimumYards + second.maximumYards - yards * 2)
            return firstDelta == secondDelta ? first.clubID < second.clubID : firstDelta < secondDelta
        }
        guard let best = matches.first, let club = input.clubs.first(where: { $0.id == best.clubID }) else {
            return .clarification(question: "Which club has a measured carry range covering \(yards) yards?", uncertainty: "Your entered carry data has no match.")
        }
        return .recommendation(club: club, target: target,
                               reason: "Your entered carry range covers \(yards) yards.",
                               uncertainty: "Conditions and misses are unmodeled.")
    }
}
