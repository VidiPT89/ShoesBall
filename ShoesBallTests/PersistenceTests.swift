import XCTest
@testable import ShoesBallCore

final class PersistenceTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("shoesball-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private struct Career: Codable, Equatable {
        var manager: String
        var clubID: Int
        var day: Int
        var seed: UInt64
        var confidence: Double
    }

    private func store(version: Int = 1, migrations: [Int: (Data) throws -> Data] = [:]) -> SaveStore {
        SaveStore(directory: directory, currentVersion: version, migrations: migrations)
    }

    private let sample = Career(manager: "Zeferino Abrantes", clubID: 12, day: 41, seed: 0xFEDC_BA98_7654_3210, confidence: 0.1 + 0.2)

    private func files() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).sorted()
    }

    func testRoundTrip() throws {
        let store = store()
        let when = Date(timeIntervalSince1970: 1_800_000_000)
        try store.save(sample, kind: "manager", slot: 1, summary: ["club": "Garças de Zambulha", "season": "2026"], savedAt: when)
        guard case .loaded(let loaded, let header) = store.load(Career.self, kind: "manager", slot: 1) else {
            return XCTFail("the save did not load")
        }
        XCTAssertEqual(loaded, sample)
        XCTAssertEqual(header.version, 1)
        XCTAssertEqual(header.kind, "manager")
        XCTAssertEqual(header.savedAt, when)
        XCTAssertEqual(header.summary["club"], "Garças de Zambulha")
        XCTAssertEqual(files(), ["manager-1.json"])
    }

    func testWholeWorldRoundTrip() throws {
        let store = store()
        var world = World.generate(seed: 3)
        var season = world.makeSeason()
        for _ in 0..<40 { SeasonRunner.simulateDay(world: &world, season: &season) }
        try store.save(world, kind: "world", slot: 0)
        let loaded = store.load(World.self, kind: "world", slot: 0).payload
        XCTAssertEqual(loaded?.players, world.players)
        XCTAssertEqual(loaded?.clubs, world.clubs)
        XCTAssertEqual(loaded?.seed, world.seed)
        XCTAssertEqual(loaded?.playerIDs(of: 7), world.playerIDs(of: 7))
    }

    func testMissingIsNotTheSameAsUnreadable() throws {
        let store = store()
        guard case .missing = store.load(Career.self, kind: "manager", slot: 0) else { return XCTFail("expected missing") }
        try Data("not json at all".utf8).write(to: store.url(kind: "manager", slot: 0))
        guard case .unreadable(let error) = store.load(Career.self, kind: "manager", slot: 0) else { return XCTFail("expected unreadable") }
        XCTAssertEqual(error, .unreadable)
        XCTAssertEqual(files(), ["manager-0.json"], "an unreadable file was touched by a load")
        XCTAssertThrowsError(try store.save(sample, kind: "manager", slot: 3)) { XCTAssertEqual($0 as? SaveError, .invalidSlot) }

        try store.save(sample, kind: "player", slot: 0)
        try FileManager.default.copyItem(at: store.url(kind: "player", slot: 0), to: store.url(kind: "manager", slot: 1))
        guard case .unreadable(.wrongKind(let found)) = store.load(Career.self, kind: "manager", slot: 1) else {
            return XCTFail("a save of another kind was accepted")
        }
        XCTAssertEqual(found, "player")
    }

    func testSavingKeepsThePreviousSaveAsBackup() throws {
        let store = store()
        var career = sample
        try store.save(career, kind: "manager", slot: 0)
        career.day = 42
        try store.save(career, kind: "manager", slot: 0)
        career.day = 43
        try store.save(career, kind: "manager", slot: 0)
        XCTAssertEqual(files(), ["manager-0.json", "manager-0.json.bak"])
        XCTAssertEqual(store.load(Career.self, kind: "manager", slot: 0).payload?.day, 43)
        let backup = try store.decode(Career.self, from: Data(contentsOf: store.backupURL(kind: "manager", slot: 0)), kind: "manager")
        XCTAssertEqual(backup.0.day, 42)
    }

    func testCorruptSaveFallsBackToTheBackup() throws {
        let store = store()
        var career = sample
        try store.save(career, kind: "manager", slot: 2)
        career.day = 99
        try store.save(career, kind: "manager", slot: 2)
        let main = store.url(kind: "manager", slot: 2)
        let damaged = Data("{\"version\":1,\"kind\":\"manager\",\"payl".utf8)
        try damaged.write(to: main)

        XCTAssertEqual(store.summaries(kind: "manager")[2].state, .recoverable(SaveHeader(version: 1, kind: "manager", savedAt: store.header(of: try Data(contentsOf: store.backupURL(kind: "manager", slot: 2)))!.savedAt, summary: [:])))
        guard case .recoveredFromBackup(let recovered, _) = store.load(Career.self, kind: "manager", slot: 2) else {
            return XCTFail("the backup was not used")
        }
        XCTAssertEqual(recovered.day, 41)
        XCTAssertEqual(files(), ["manager-2.json", "manager-2.json.bak", "manager-2.json.corrupt-1"])
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: main.path + ".corrupt-1")), damaged)
        // The slot is whole again.
        guard case .loaded(let again, _) = store.load(Career.self, kind: "manager", slot: 2) else { return XCTFail("not restored") }
        XCTAssertEqual(again.day, 41)
    }

    func testUnreadableFilesAreRenamedNeverOverwritten() throws {
        let store = store()
        let main = store.url(kind: "manager", slot: 0)
        for round in 1...3 {
            let rubbish = Data("rubbish \(round)".utf8)
            try rubbish.write(to: main)
            try store.save(sample, kind: "manager", slot: 0)
            XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: main.path + ".corrupt-\(round)")), rubbish)
            XCTAssertEqual(store.load(Career.self, kind: "manager", slot: 0).payload, sample)
        }
        XCTAssertEqual(files().filter { $0.contains(".corrupt-") }.count, 3)
    }

    func testTruncatedFilesNeverCrash() throws {
        let store = store()
        try store.save(World.generate(seed: 1), kind: "world", slot: 0)
        let full = try Data(contentsOf: store.url(kind: "world", slot: 0))
        try FileManager.default.removeItem(at: store.url(kind: "world", slot: 0))
        for length in [0, 1, 2, 17, 300, full.count / 3, full.count / 2, full.count - 2, full.count - 1] {
            try full.prefix(length).write(to: store.url(kind: "world", slot: 0))
            guard case .unreadable = store.load(World.self, kind: "world", slot: 0) else {
                return XCTFail("a file cut at \(length) bytes was accepted")
            }
            XCTAssertEqual(store.summaries(kind: "world")[0].state, .unreadable)
        }
        // Valid JSON of the wrong shape is refused as well.
        try Data("{\"version\":1,\"kind\":\"world\",\"savedAt\":0,\"summary\":{},\"payload\":{\"clubs\":7}}".utf8)
            .write(to: store.url(kind: "world", slot: 0))
        guard case .unreadable = store.load(World.self, kind: "world", slot: 0) else { return XCTFail("wrong shape accepted") }
    }

    // MARK: Migration

    /// The save as version 3 writes it: `coach` became `manager`, `trust` became `confidence`, two fields arrived.
    private struct CareerV3: Codable, Equatable {
        var manager: String
        var clubID: Int
        var day: Int
        var seed: UInt64
        var confidence: Double
        var objectives: [String]
        var difficulty: Int
    }

    private static let versionOneFile = """
        {"version":1,"kind":"manager","savedAt":1700000000,"summary":{"club":"Fenhollow Cutlers"},
         "payload":{"coach":"Bernd Winkler","clubID":31,"day":120,"seed":18364758544493064720,"trust":64}}
        """

    private var chain: [Int: (Data) throws -> Data] {
        [
            // 1 → 2: the field was renamed and confidence moved from 0...100 to 0...1.
            1: SaveMigration.object { save in
                save["manager"] = save.removeValue(forKey: "coach") ?? ""
                let trust = (save.removeValue(forKey: "trust") as? NSNumber)?.doubleValue ?? 50
                save["confidence"] = trust / 100
            },
            // 2 → 3: board objectives and difficulty arrived.
            2: SaveMigration.object { save in
                save["objectives"] = [String]()
                save["difficulty"] = 2
            },
        ]
    }

    func testOldSaveIsMigratedThroughTheWholeChain() throws {
        let store = store(version: 3, migrations: chain)
        try Data(PersistenceTests.versionOneFile.utf8).write(to: store.url(kind: "manager", slot: 0))
        XCTAssertEqual(store.summaries(kind: "manager")[0].state,
                       .ready(SaveHeader(version: 1, kind: "manager", savedAt: Date(timeIntervalSince1970: 1_700_000_000),
                                         summary: ["club": "Fenhollow Cutlers"])))
        guard case .loaded(let career, let header) = store.load(CareerV3.self, kind: "manager", slot: 0) else {
            return XCTFail("the old save did not load")
        }
        XCTAssertEqual(header.version, 1)
        XCTAssertEqual(career, CareerV3(manager: "Bernd Winkler", clubID: 31, day: 120, seed: 18_364_758_544_493_064_720,
                                        confidence: 0.64, objectives: [], difficulty: 2))
        // Saving writes the current version; the old file stays as the backup.
        try store.save(career, kind: "manager", slot: 0)
        guard case .loaded(let again, let newHeader) = store.load(CareerV3.self, kind: "manager", slot: 0) else { return XCTFail() }
        XCTAssertEqual(again, career)
        XCTAssertEqual(newHeader.version, 3)
    }

    func testMigrationProblemsAreReportedNotThrownAway() throws {
        let gap = store(version: 3, migrations: [1: chain[1]!])
        try Data(PersistenceTests.versionOneFile.utf8).write(to: gap.url(kind: "manager", slot: 0))
        guard case .unreadable(.missingMigration(let from)) = gap.load(CareerV3.self, kind: "manager", slot: 0) else {
            return XCTFail("a missing step went unnoticed")
        }
        XCTAssertEqual(from, 2)

        let old = store(version: 1)
        try store(version: 3, migrations: chain).save(sample, kind: "manager", slot: 1)
        guard case .unreadable(.newerVersion(let version)) = old.load(Career.self, kind: "manager", slot: 1) else {
            return XCTFail("a newer save was opened by an older version")
        }
        XCTAssertEqual(version, 3)
        XCTAssertEqual(files(), ["manager-0.json", "manager-1.json"])
    }

    // MARK: Export, import, slots

    func testExportThenImportGivesBackTheOriginal() throws {
        let store = store()
        try store.save(sample, kind: "manager", slot: 0, summary: ["club": "Vetrai Querciola"], savedAt: Date(timeIntervalSince1970: 1_750_000_000))
        let folder = directory.appendingPathComponent("exports")
        let file = try store.export(kind: "manager", slot: 0, to: folder)
        XCTAssertEqual(file.pathExtension, "shoesball")
        XCTAssertEqual(try Data(contentsOf: file), try Data(contentsOf: store.url(kind: "manager", slot: 0)))

        let elsewhere = SaveStore(directory: directory.appendingPathComponent("other-device"), currentVersion: 1)
        let imported = try elsewhere.importSave(Career.self, from: file, kind: "manager", slot: 2)
        XCTAssertEqual(imported, sample)
        guard case .loaded(let loaded, let header) = elsewhere.load(Career.self, kind: "manager", slot: 2) else { return XCTFail() }
        XCTAssertEqual(loaded, sample)
        XCTAssertEqual(header.summary, ["club": "Vetrai Querciola"])
        XCTAssertEqual(header.savedAt, Date(timeIntervalSince1970: 1_750_000_000))
        XCTAssertEqual(try Data(contentsOf: elsewhere.url(kind: "manager", slot: 2)), try Data(contentsOf: file))

        XCTAssertThrowsError(try store.export(kind: "manager", slot: 1, to: folder)) { XCTAssertEqual($0 as? SaveError, .nothingToExport) }
        XCTAssertThrowsError(try elsewhere.importSave(Career.self, from: file, kind: "player", slot: 0)) {
            XCTAssertEqual($0 as? SaveError, .wrongKind(found: "manager"))
        }
        let broken = folder.appendingPathComponent("broken.shoesball")
        try Data("{".utf8).write(to: broken)
        XCTAssertThrowsError(try elsewhere.importSave(Career.self, from: broken, kind: "manager", slot: 2))
        XCTAssertEqual(elsewhere.load(Career.self, kind: "manager", slot: 2).payload, sample, "a failed import damaged the slot")
    }

    func testOldExportIsMigratedOnImport() throws {
        let file = directory.appendingPathComponent("old.shoesball")
        try Data(PersistenceTests.versionOneFile.utf8).write(to: file)
        let store = store(version: 3, migrations: chain)
        let career = try store.importSave(CareerV3.self, from: file, kind: "manager", slot: 1)
        XCTAssertEqual(career.manager, "Bernd Winkler")
        XCTAssertEqual(store.summaries(kind: "manager")[1].state,
                       .ready(SaveHeader(version: 3, kind: "manager", savedAt: Date(timeIntervalSince1970: 1_700_000_000),
                                         summary: ["club": "Fenhollow Cutlers"])))
    }

    func testThreeSlotsPerKindAreListedIndependently() throws {
        let store = store()
        XCTAssertEqual(store.summaries(kind: "manager").map(\.state), [.empty, .empty, .empty])
        try store.save(sample, kind: "manager", slot: 0, summary: ["club": "A"])
        try store.save(sample, kind: "manager", slot: 2, summary: ["club": "C"])
        try store.save(sample, kind: "player", slot: 1, summary: ["name": "B"])
        let manager = store.summaries(kind: "manager")
        XCTAssertEqual(manager.count, SaveStore.slotCount)
        XCTAssertEqual(manager.map(\.slot), [0, 1, 2])
        if case .ready(let header) = manager[0].state { XCTAssertEqual(header.summary["club"], "A") } else { XCTFail() }
        XCTAssertEqual(manager[1].state, .empty)
        if case .ready(let header) = manager[2].state { XCTAssertEqual(header.summary["club"], "C") } else { XCTFail() }
        let player = store.summaries(kind: "player")
        if case .ready(let header) = player[1].state { XCTAssertEqual(header.summary["name"], "B") } else { XCTFail() }
        XCTAssertEqual(player[0].state, .empty)

        try store.delete(kind: "manager", slot: 0)
        XCTAssertEqual(store.summaries(kind: "manager")[0].state, .empty)
        guard case .missing = store.load(Career.self, kind: "manager", slot: 0) else { return XCTFail() }
        XCTAssertNotNil(store.load(Career.self, kind: "manager", slot: 2).payload)
    }
}
