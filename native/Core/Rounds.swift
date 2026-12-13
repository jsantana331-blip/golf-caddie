import Foundation

public struct Course: Decodable, Identifiable {
    public let id: String
    public let course: String
    public let tees: [Tee]

    public static func load(from directory: URL) throws -> [Course] {
        struct Catalog: Decodable {
            struct Entry: Decodable { let file: String }
            let courses: [Entry]
        }
        let decoder = JSONDecoder()
        let index = try decoder.decode(Catalog.self, from: Data(contentsOf: directory.appendingPathComponent("index.json")))
        return try index.courses.map {
            try decoder.decode(Course.self, from: Data(contentsOf: directory.appendingPathComponent($0.file)))
        }
    }
}

public struct Tee: Decodable, Identifiable {
    public let id: String
    public let name: String
    public let playable: Bool?
    public let holes: [Hole]
}

public struct Hole: Codable, Equatable, Identifiable {
    public let n: Int
    public let par: Int
    public let yards: Int
    public let verifiedHazard: String?
    public var id: Int { n }
}

public struct HoleResult: Codable, Equatable {
    public var score: Int?
    public var putts: Int?
    public var penalties: Int?
    public var tee: String?
    public var gir: Bool?
    public var note: String?

    var valid: Bool {
        (score.map { (1...9_007_199_254_740_991).contains($0) } ?? true)
        && (putts.map { (0...9_007_199_254_740_991).contains($0) } ?? true)
        && (penalties.map { (0...9_007_199_254_740_991).contains($0) } ?? true)
        && (tee.map { ["Fairway", "Left", "Right", "Trouble"].contains($0) } ?? true)
        && (note?.utf16.count ?? 0) <= 240
    }

    var hasResult: Bool {
        score != nil || putts != nil || penalties != nil || tee != nil || gir != nil
        || !(note ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public struct Round: Codable, Equatable, Identifiable {
    public struct Config: Codable, Equatable {
        public let course: String
        public let tee: String
        public let holes: [Hole]
    }

    public let schemaVersion: Int
    public let id: String
    public let courseId: String
    public let teeId: String
    public let startedAt: String
    public let config: Config
    public private(set) var activeHole: Int
    public private(set) var results: [Int: HoleResult]
    public fileprivate(set) var completedAt: String?
    public fileprivate(set) var practicePlan: PracticePlan?
    public fileprivate(set) var practiceAttempt: PracticeAttempt?
    public fileprivate(set) var focusFromRoundID: String?
    public var played: Int { results.values.compactMap(\.score).count }
    public var strokes: Int { results.values.compactMap(\.score).reduce(0, +) }
    public var relative: Int {
        config.holes.reduce(0) { total, hole in
            total + (results[hole.n]?.score.map { $0 - hole.par } ?? 0)
        }
    }

    init(course: Course, tee: Tee) {
        schemaVersion = 1
        id = UUID().uuidString
        courseId = course.id
        teeId = tee.id
        startedAt = ISO8601DateFormatter().string(from: Date())
        config = Config(course: course.course, tee: tee.name, holes: tee.holes)
        activeHole = tee.holes.first?.n ?? 1
        results = [:]
    }

    public mutating func record(_ result: HoleResult, on number: Int) throws {
        guard let hole = config.holes.first(where: { $0.n == number }),
              result.valid, hole.par != 3 || result.tee == nil else { throw RoundError.invalidScorecard }
        if number > activeHole, results[number]?.score == nil, result.hasResult {
            activeHole = number
        }
        results[number] = result
    }

    public mutating func advance(from number: Int) {
        guard number == activeHole, results[number]?.score != nil,
              let next = config.holes.first(where: { $0.n == number + 1 }) else { return }
        activeHole = next.n
    }

    func validate() throws {
        guard schemaVersion == 1, !id.isEmpty, !startedAt.isEmpty,
              config.holes.map(\.n) == Array(1...18),
              config.holes.allSatisfy({ (3...6).contains($0.par) && $0.yards > 0 }),
              (1...18).contains(activeHole) else { throw RoundError.invalidScorecard }
        for (number, result) in results {
            guard (1...18).contains(number), result.valid,
                  config.holes[number - 1].par != 3 || result.tee == nil else { throw RoundError.invalidScorecard }
        }
    }
}

public enum RoundError: LocalizedError {
    case invalidScorecard, activeRound, noActiveRound, invalidArchive, invalidPracticeAttempt, invalidCarry
    public var errorDescription: String? {
        switch self {
        case .invalidScorecard: return "This scorecard contains an invalid value."
        case .activeRound: return "Finish or resume your active round before starting another."
        case .noActiveRound: return "There is no active round."
        case .invalidArchive: return "This file is not a supported Caddie backup."
        case .invalidPracticeAttempt: return "Enter a valid result for a saved drill."
        case .invalidCarry: return "Enter a club and a measured carry range from 1 to 500 yards."
        }
    }
}

public struct RoundStore: Codable {
    public private(set) var active: Round?
    public private(set) var history: [Round] = []
    // Keep complete source snapshots, including fields outside the native scorecard projection.
    private var importedBackups: [Data] = []
    private var savedBag: Bag?
    public var bag: Bag { savedBag ?? Bag() }

    public init() {}

    public var latestPracticeRound: Round? {
        history.first { $0.practicePlan != nil }
    }

    public mutating func recordCarry(clubName: String, minimum: Int, maximum: Int) throws {
        var next = bag
        try next.recordCarry(clubName: clubName, minimum: minimum, maximum: maximum)
        savedBag = next
    }

    public mutating func removeClub(_ id: String) {
        var next = bag
        next.removeClub(id)
        savedBag = next
    }

    public static func load(from url: URL) throws -> RoundStore {
        do {
            let store = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
            try store.active?.validate()
            for round in store.history { try round.validate() }
            return store
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return Self()
        }
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }

    public mutating func start(_ course: Course, tee: Tee) throws {
        guard active == nil else { throw RoundError.activeRound }
        guard tee.playable != false else { throw RoundError.invalidScorecard }
        var round = Round(course: course, tee: tee)
        round.focusFromRoundID = latestPracticeRound?.id
        try round.validate()
        active = round
    }

    public mutating func record(_ result: HoleResult, on number: Int) throws {
        guard active != nil else { throw RoundError.noActiveRound }
        try active?.record(result, on: number)
    }

    public mutating func advance(from number: Int) {
        active?.advance(from: number)
    }

    public mutating func finish() throws {
        guard var round = active else { throw RoundError.noActiveRound }
        round.completedAt = ISO8601DateFormatter().string(from: Date())
        round.practicePlan = PracticePlan.build(for: round)
        history.insert(round, at: 0)
        active = nil
    }

    public mutating func recordPractice(roundID: String, successes: Int) throws {
        guard let index = history.firstIndex(where: { $0.id == roundID }),
              let plan = history[index].practicePlan, (0...plan.repetitions).contains(successes) else {
            throw RoundError.invalidPracticeAttempt
        }
        history[index].practiceAttempt = PracticeAttempt(
            completedAt: ISO8601DateFormatter().string(from: Date()), successes: successes)
    }

    public func priorPractice(for round: Round) -> Round? {
        history.first { $0.id == round.focusFromRoundID && $0.practicePlan != nil }
    }
}

public struct ImportPreview {
    public fileprivate(set) var added = 0
    public fileprivate(set) var duplicates = 0
    public fileprivate(set) var activeConflict = false
}

extension RoundStore {
    public func preparingImport(_ data: Data) throws -> (store: Self, preview: ImportPreview) {
        struct Backup: Decodable {
            let format: String
            let memory: Memory
        }
        struct Memory: Decodable {
            let schemaVersion: Int
            let active: Round?
            let history: [Round]
        }
        guard data.count <= 20_000_000 else { throw RoundError.invalidArchive }
        let archive = try JSONDecoder().decode(Backup.self, from: data)
        guard archive.format == "caddie-pwa-backup-v1", archive.memory.schemaVersion == 3 else {
            throw RoundError.invalidArchive
        }
        var next = self
        var preview = ImportPreview()
        var ids = Set(history.map(\.id) + [active?.id].compactMap { $0 })
        for var round in archive.memory.history {
            try round.validate()
            guard let completion = round.completedAt, !completion.isEmpty else { throw RoundError.invalidArchive }
            round.practicePlan = nil
            round.practiceAttempt = nil
            round.focusFromRoundID = nil
            if ids.insert(round.id).inserted {
                next.history.append(round)
                preview.added += 1
            } else {
                preview.duplicates += 1
            }
        }
        if var round = archive.memory.active {
            try round.validate()
            guard round.completedAt == nil else { throw RoundError.invalidArchive }
            round.practicePlan = nil
            round.practiceAttempt = nil
            round.focusFromRoundID = nil
            if ids.contains(round.id) {
                preview.duplicates += 1
            } else if next.active != nil {
                preview.activeConflict = true
            } else {
                next.active = round
                preview.added += 1
            }
        }
        if preview.added > 0, !next.importedBackups.contains(data) { next.importedBackups.append(data) }
        return (next, preview)
    }
}
