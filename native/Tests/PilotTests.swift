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
        func input(yards: Int?, lie: ShotLie?, target: String?) -> AdviceInput {
            AdviceInput(activeHole: hole, confirmedCarryYards: yards, lie: lie, confirmedTarget: target,
                carryRanges: [.init(clubID: "8i", minimumYards: 142, maximumYards: 150)],
                misses: [], weather: nil, photo: nil)
        }
        let confirmed = input(yards: 145, lie: .fairway, target: "center green")
        XCTAssertEqual(service.advice(for: confirmed, restricted: true), .restricted)
        XCTAssertEqual(service.advice(for: confirmed, restricted: false),
            .recommendation(clubID: "8i", target: "center green",
                reason: "Your entered carry range covers 145 yards.", uncertainty: "Conditions and misses are unmodeled."))
        for evidence in [input(yards: nil, lie: .fairway, target: "center green"),
                         input(yards: 145, lie: .bunker, target: "center green"),
                         input(yards: 160, lie: .fairway, target: "center green"),
                         input(yards: 145, lie: .fairway, target: nil)] {
            guard case .clarification = service.advice(for: evidence, restricted: false) else {
                return XCTFail("Incomplete or unsupported evidence yielded a recommendation")
            }
        }
    }
}
