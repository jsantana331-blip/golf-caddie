import Foundation
import XCTest
@testable import CaddieCore

final class PilotTests: XCTestCase {
    private var catalogURL: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("data/courses")
    }

    func testVerifiedTeesAndOfflineResume() throws {
        let courses = try Course.load(from: catalogURL)
        XCTAssertEqual(courses.map(\.id), ["nevel-meade", "long-run"])
        XCTAssertEqual(courses[1].tees.filter { $0.playable != false }.map(\.id), ["blue", "white", "yellow", "red"])
        let course = courses[0]
        let tee = try XCTUnwrap(course.tees.first)
        XCTAssertEqual(tee.holes.map(\.yards).reduce(0, +), 6253)

        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        var store = try RoundStore.load(from: file)
        try store.start(course, tee: tee)
        XCTAssertThrowsError(try store.start(course, tee: tee))
        XCTAssertThrowsError(try store.record(HoleResult(score: 0), on: 1))
        store.advance(from: 1)
        XCTAssertEqual(store.active?.activeHole, 1)
        try store.record(HoleResult(score: 5, putts: 0, penalties: 0), on: 1)
        store.advance(from: 1)
        try store.record(HoleResult(penalties: 0), on: 2)
        try store.save(to: file)

        var resumed = try RoundStore.load(from: file)
        XCTAssertEqual(resumed.active?.activeHole, 2)
        XCTAssertEqual(resumed.active?.played, 1)
        XCTAssertEqual(resumed.active?.relative, 1)
        XCTAssertEqual(resumed.active?.results[1]?.putts, 0)
        XCTAssertEqual(resumed.active?.results[2]?.penalties, 0)
        XCTAssertNil(resumed.active?.results[2]?.score)
        try resumed.record(HoleResult(score: 4), on: 1)
        XCTAssertEqual(resumed.active?.activeHole, 2)
        try resumed.finish()
        try resumed.save(to: file)
        let finished = try RoundStore.load(from: file)
        XCTAssertNil(finished.active)
        XCTAssertEqual(finished.history.first?.played, 1)
        XCTAssertEqual(finished.history.first?.strokes, 4)
    }

    func testImportPreservesPartialZeroAndActiveHoleAndDeduplicates() throws {
        guard let path = ProcessInfo.processInfo.environment["CADDIE_PARITY_OUTPUT"] else {
            throw XCTSkip("Set CADDIE_PARITY_OUTPUT to the shared fixture produced by the PWA browser test.")
        }
        let source = try Data(contentsOf: URL(fileURLWithPath: path))
        let fresh = RoundStore()
        let imported = try fresh.preparingImport(source)
        XCTAssertNil(fresh.active)
        XCTAssertEqual(imported.preview.added, 2)
        XCTAssertEqual(imported.store.active?.activeHole, 8)
        XCTAssertEqual(imported.store.active?.played, 1)
        XCTAssertEqual(imported.store.active?.strokes, 4)
        XCTAssertEqual(imported.store.active?.relative, 0)
        XCTAssertEqual(imported.store.history.first?.results[1]?.putts, 0)
        XCTAssertEqual(imported.store.history.first?.results[1]?.gir, false)
        XCTAssertNil(imported.store.history.first?.results[2]?.score)
        XCTAssertEqual(try imported.store.preparingImport(source).preview.duplicates, 2)

        let course = try XCTUnwrap(Course.load(from: catalogURL).first)
        var conflicting = RoundStore()
        try conflicting.start(course, tee: course.tees[0])
        let preview = try conflicting.preparingImport(source)
        XCTAssertTrue(preview.preview.activeConflict)
        XCTAssertEqual(preview.store.active?.id, conflicting.active?.id)
        XCTAssertEqual(preview.preview.added, 1)
        XCTAssertThrowsError(try conflicting.preparingImport(Data("{}".utf8)))
    }

    func testSimulatedAdviceRequiresGroundingAndHonorsRestriction() throws {
        let hole = try XCTUnwrap(Course.load(from: catalogURL).first?.tees.first?.holes.first)
        let service = AdviceService(provider: SimulatedAdviceProvider())
        let iron = Club(id: "8i", name: "8 iron")
        func input(yards: Int?, lie: ShotLie?, target: String?) -> AdviceInput {
            AdviceInput(activeHole: hole, confirmedCarryYards: yards, lie: lie, confirmedTarget: target,
                clubs: [iron],
                carryRanges: [.init(clubID: "8i", minimumYards: 142, maximumYards: 150)],
                misses: [], weather: nil, photo: nil)
        }
        let confirmed = input(yards: 145, lie: .fairway, target: "center green")
        XCTAssertEqual(service.advice(for: confirmed, capability: .restricted), .restricted)
        XCTAssertEqual(service.advice(for: confirmed, capability: .coaching),
            .recommendation(club: iron, target: "center green",
                reason: "Your entered carry range covers 145 yards.", uncertainty: "Conditions and misses are unmodeled."))
        for evidence in [input(yards: nil, lie: .fairway, target: "center green"),
                         input(yards: 145, lie: .bunker, target: "center green"),
                         input(yards: 160, lie: .fairway, target: "center green"),
                         input(yards: 145, lie: .fairway, target: nil)] {
            guard case .clarification = service.advice(for: evidence, capability: .coaching) else {
                return XCTFail("Incomplete or unsupported evidence yielded a recommendation")
            }
        }
    }

    func testBagValidatesUpdatesAndPersistsMeasuredCarry() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        var store = RoundStore()
        try store.recordCarry(clubName: "8i", minimum: 142, maximum: 150)
        let club = try XCTUnwrap(store.bag.clubs.first)
        XCTAssertThrowsError(try store.recordCarry(clubName: "8i", minimum: 200, maximum: 150))
        try store.recordCarry(clubName: " 8I ", minimum: 140, maximum: 149)
        XCTAssertEqual(store.bag.clubs, [club])
        try store.save(to: file)
        var restored = try RoundStore.load(from: file)
        XCTAssertEqual(restored.bag.carryRanges, [CarryRange(clubID: club.id, minimumYards: 140, maximumYards: 149)])
        restored.removeClub(club.id)
        XCTAssertTrue(restored.bag.clubs.isEmpty)
        XCTAssertTrue(restored.bag.carryRanges.isEmpty)
    }

    func testPracticeUsesRecordedEvidenceAndCarriesForwardToNextRound() throws {
        let course = try XCTUnwrap(Course.load(from: catalogURL).first)
        var store = RoundStore()
        try store.start(course, tee: course.tees[0])
        try store.record(HoleResult(score: 6, putts: 3, penalties: 0), on: 1)
        try store.record(HoleResult(score: 5), on: 2)
        try store.record(HoleResult(putts: 4, penalties: 3), on: 3)
        try store.finish()
        let first = try XCTUnwrap(store.latestPracticeRound)
        XCTAssertEqual(first.practicePlan?.focus, .lagPutting)
        XCTAssertEqual(first.practicePlan?.baseline, PracticeEvidence(affectedHoles: 1, recordedHoles: 1))
        XCTAssertThrowsError(try store.recordPractice(roundID: first.id, successes: 10))
        try store.recordPractice(roundID: first.id, successes: 0)
        try store.start(course, tee: course.tees[0])
        let next = try XCTUnwrap(store.active)
        XCTAssertEqual(store.priorPractice(for: next)?.practiceAttempt?.successes, 0)
        try store.record(HoleResult(score: 4, putts: 2), on: 1)
        try store.finish()
        let later = try XCTUnwrap(store.history.first)
        XCTAssertEqual(PracticePlan.evidence(for: later, focus: .lagPutting),
                       PracticeEvidence(affectedHoles: 0, recordedHoles: 1))
        XCTAssertEqual(store.priorPractice(for: later)?.id, first.id)
    }
}
