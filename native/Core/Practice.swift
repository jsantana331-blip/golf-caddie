import Foundation

public struct PracticeEvidence: Codable, Equatable {
    public let affectedHoles: Int
    public let recordedHoles: Int

    public var summary: String { "\(affectedHoles) of \(recordedHoles) recorded holes" }
}

public struct PracticePlan: Codable, Equatable {
    public enum Focus: String, Codable {
        case avoidPenalties, lagPutting, puttingBaseline
    }

    public let focus: Focus
    public let baseline: PracticeEvidence?
    public let repetitions: Int
    public let successTarget: Int

    public var title: String {
        switch focus {
        case .avoidPenalties: return "Choose a wider landing area"
        case .lagPutting: return "Improve first-putt distance control"
        case .puttingBaseline: return "Establish a putting baseline"
        }
    }

    public var drill: String {
        switch focus {
        case .avoidPenalties:
            return "Pick two visible markers on the range as a fairway. Use a tee club and aim midway between them. Count shots that land inside the markers."
        case .lagPutting, .puttingBaseline:
            return "Putt from three different long distances to a hole. Count first putts that finish within one putter length."
        }
    }

    public var criterion: String { "Complete \(repetitions) attempts. Aim for \(successTarget) successes." }

    public var metric: String {
        focus == .avoidPenalties ? "Holes with penalties" : "Holes with three or more putts"
    }

    static func build(for round: Round) -> PracticePlan {
        let penalties = evidence(for: round, focus: .avoidPenalties)
        let putts = evidence(for: round, focus: .lagPutting)
        if let penalties, penalties.affectedHoles > 0 {
            return PracticePlan(focus: .avoidPenalties, baseline: penalties, repetitions: 10, successTarget: 7)
        }
        if let putts, putts.affectedHoles > 0 {
            return PracticePlan(focus: .lagPutting, baseline: putts, repetitions: 9, successTarget: 6)
        }
        return PracticePlan(focus: .puttingBaseline, baseline: putts, repetitions: 9, successTarget: 6)
    }

    public static func evidence(for round: Round, focus: Focus) -> PracticeEvidence? {
        // Unscored holes and blank performance fields do not contribute to coaching comparisons.
        let scored = round.results.values.filter { $0.score != nil }
        let values: [Int]
        let boundary: Int
        switch focus {
        case .avoidPenalties:
            values = scored.compactMap(\.penalties)
            boundary = 1
        case .lagPutting, .puttingBaseline:
            values = scored.compactMap(\.putts)
            boundary = 3
        }
        guard !values.isEmpty else { return nil }
        return PracticeEvidence(affectedHoles: values.filter { $0 >= boundary }.count, recordedHoles: values.count)
    }
}

public struct PracticeAttempt: Codable, Equatable {
    public let completedAt: String
    public let successes: Int
}
