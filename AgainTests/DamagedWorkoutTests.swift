import XCTest
@testable import Again

/// A workout that can't be read costs neither the others nor itself (#47): it stays in the file as it
/// was through every save, export and backup. Uses its own folder.
@MainActor
final class DamagedWorkoutTests: XCTestCase {
    private var dir: URL!
    private var file: SaveFile!

    private let good = #"{"id":"00000000-0000-0000-0000-000000000001","name":"Upper Body","start":786898800,"exercises":[]}"#
    private let later = #"{"id":"00000000-0000-0000-0000-000000000002","name":"Lower Body","start":786985200,"exercises":[]}"#
    private let noStart = #"{"name":"No start","volume":0.1234567890123456789,"big":12345678901234567890,"exercises":[{"name":"Squat","sets":[{"weightKg":102.0582938,"reps":5,"done":true,"new":null}]}]}"#
    private let wrongType = #"{"name":"Wrong \u00e9","start":786898800,"exercises":[{"name":"Row","sets":[{"reps":"five"}]}]}"#

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("damaged-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = SaveFile(directory: dir)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func write(_ finished: [String], active: String? = nil, version: Int? = 2) throws {
        let parts = [version.map { "\"schemaVersion\":\($0)" }, "\"finished\":[\(finished.joined(separator: ","))]",
                     active.map { "\"active\":\($0)" }, "\"settings\":{\"weeklyGoal\":4}"]
        try Data("{\(parts.compactMap { $0 }.joined(separator: ","))}".utf8).write(to: file.url)
    }

    private func json(_ text: String) throws -> JSONValue { try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)) }

    /// The entries of `finished`, and `active`, as they stand in a file.
    private func raw(_ url: URL) throws -> (finished: [JSONValue], active: JSONValue?) {
        guard case .object(let o) = try JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: url)),
              case .array(let all)? = o["finished"] else { throw CocoaError(.fileReadCorruptFile) }
        return (all, o["active"])
    }

    func testOneBadWorkoutAmongGoodOnesStaysThroughSaves() async throws {
        try write([good, noStart, later])
        var store = Store(file: file)
        XCTAssertNil(store.recovery)
        XCTAssertNil(store.readOnlyReason)
        XCTAssertEqual(store.finished.map(\.name), ["Upper Body", "Lower Body"])
        XCTAssertEqual(store.damaged.count, 1)
        XCTAssertEqual(store.settings.weeklyGoal, 4)

        // An ordinary save, a disk-first one, and another round through a launch.
        store.settings.weeklyGoal = 5
        store.flushSave()
        XCTAssertTrue(try raw(file.url).finished.contains(try json(noStart)))
        let removed = await store.removeWorkout(store.finished[0].id)
        XCTAssertTrue(removed)
        store = Store(file: file)
        store.settings.weeklyGoal = 6
        store.flushSave()
        let end = try raw(file.url).finished
        XCTAssertEqual(end.count, 2)
        XCTAssertTrue(end.contains(try json(noStart)))
        XCTAssertEqual(Store(file: file).damaged.count, 1)
        // The digits themselves, not only what they parse to.
        let text = try String(contentsOf: file.url, encoding: .utf8)
        for number in ["0.1234567890123456789", "12345678901234567890", "102.0582938"] { XCTAssertTrue(text.contains(number), number) }
    }

    func testSeveralBadWorkoutsAndNothingElse() throws {
        try write([noStart, wrongType, "7", "null"])
        let store = Store(file: file)
        XCTAssertNil(store.recovery)
        XCTAssertTrue(store.finished.isEmpty)
        XCTAssertEqual(store.damaged.count, 4)
        store.settings.weeklyGoal = 5
        store.flushSave()
        XCTAssertEqual(try raw(file.url).finished, [try json(noStart), try json(wrongType), .int(7), .null])
    }

    /// It stays under `active`, and makes room when another workout is live.
    func testABadLiveWorkoutMakesRoomForANewOne() async throws {
        try write([good], active: wrongType)
        var store = Store(file: file)
        XCTAssertNil(store.active)
        XCTAssertFalse(store.offerResume)
        XCTAssertEqual(store.damaged.count, 1)
        store.settings.weeklyGoal = 5
        store.flushSave()
        XCTAssertEqual(try raw(file.url).active, try json(wrongType))

        store.begin(name: "Push", items: [("Bench press", 1)])
        store.flushSave()
        XCTAssertTrue(try raw(file.url).finished.contains(try json(wrongType)))
        store = Store(file: file)
        XCTAssertEqual(store.active?.name, "Push")
        XCTAssertEqual(store.damaged.count, 1)

        // Finishing the new one keeps it too.
        store.updateSet(store.active!.exercises[0].id, store.active!.exercises[0].sets[0].id) { $0.reps = 5; $0.done = true }
        let saved = await store.finish()
        XCTAssertNotNil(saved)
        XCTAssertTrue(try raw(file.url).finished.contains(try json(wrongType)))
        XCTAssertEqual(Store(file: file).finished.count, 2)
    }

    func testOldFilesKeepTheirBadWorkoutWhenUpgraded() throws {
        for version in [nil, 0, 1] {
            try write([good, noStart], version: version)
            let store = Store(file: file)
            XCTAssertEqual(store.finished.count, 1)
            store.settings.weeklyGoal = 5
            store.flushSave()
            XCTAssertEqual(try raw(file.url).finished.last, try json(noStart))
            guard case .loaded(let snap) = file.load() else { return XCTFail("expected .loaded") }
            XCTAssertEqual(snap.schemaVersion, SaveFile.currentVersion)
            XCTAssertEqual(snap.damaged.count, 1)
        }
    }

    // MARK: Templates, exercises, settings

    private let goodTemplate = #"{"id":"00000000-0000-0000-0000-00000000000A","name":"Push","items":[{"exerciseName":"Squat","sets":3}]}"#
    private let badTemplate = #"{"name":"Pull","items":[{"sets":3,"note":"no exercise"}]}"#
    private let goodExercise = #"{"name":"Sled drag","logType":"duration"}"#
    private let badExercise = #"{"name":7,"cues":["Slow"]}"#

    /// Writes a whole file from its keys.
    private func write(_ keys: [String: String]) throws {
        try Data("{\(keys.map { "\"\($0)\":\($1)" }.joined(separator: ","))}".utf8).write(to: file.url)
    }

    private func value(_ key: String, _ url: URL? = nil) throws -> JSONValue? {
        guard case .object(let o) = try JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: url ?? file.url)) else { return nil }
        return o[key]
    }

    private func has(_ key: String, _ entry: String, _ url: URL? = nil) throws -> Bool {
        guard case .array(let all)? = try value(key, url) else { return false }
        return all.contains(try json(entry))
    }

    func testABadTemplateOrExerciseAlone() async throws {
        for version in ["null", "0", "1", "2"] {
            for (key, good, bad) in [("templates", goodTemplate, badTemplate), ("customExercises", goodExercise, badExercise)] {
                try write(["schemaVersion": version, "finished": "[\(self.good)]", key: "[\(bad),\(good)]"])
                let store = Store(file: file)
                XCTAssertNil(store.recovery)
                XCTAssertEqual(store.finished.count, 1)
                XCTAssertEqual(store.templates.count + store.customExercises.count, 1)
                XCTAssertEqual(store.damaged.count, 1)
                store.settings.weeklyGoal = 5
                store.flushSave()
                XCTAssertTrue(try has(key, bad))
                let next = Store(file: file)
                XCTAssertEqual(next.damaged, store.damaged)
                let ok = await next.saveTemplate(Template(name: "New"), isNew: true)
                XCTAssertTrue(ok)
                XCTAssertTrue(try has(key, bad))
            }
        }
    }

    func testEveryKindAtOnceAndInTheExport() async throws {
        try write(["finished": "[\(good),\(noStart)]", "active": wrongType, "templates": "[\(goodTemplate),\(badTemplate)]",
                   "customExercises": "[\(badExercise)]", "settings": #"{"unit":"stone","weeklyGoal":4}"#])
        let store = Store(file: file)
        XCTAssertEqual(store.damaged.count, 4)
        XCTAssertEqual(store.damaged.title, "4 items can’t be opened")
        XCTAssertTrue(store.damaged.detail.hasPrefix("2 workouts, 1 template, and 1 custom exercise. One of them is your current workout. "))
        store.settings.weeklyGoal = 5
        store.flushSave()
        let urls = try await store.makeExport()
        defer { urls.forEach(ExportFile.remove) }
        for url in [file.url, try XCTUnwrap(urls.first)] {
            XCTAssertTrue(try has("finished", noStart, url))
            XCTAssertEqual(try value("active", url), try json(wrongType))
            XCTAssertTrue(try has("templates", badTemplate, url))
            XCTAssertTrue(try has("customExercises", badExercise, url))
            XCTAssertEqual(try value("settings", url).map { "\($0)".contains("stone") }, true)
        }
        XCTAssertEqual(Store(file: file).damaged, store.damaged)
    }

    /// Not a list at all: one damaged entry, never a reason to hide the history.
    func testTemplatesAndExercisesThatAreNotLists() throws {
        for key in ["templates", "customExercises"] {
            for raw in [#"{"a":[1,2.5]}"#, #""text""#, "7"] {
                try write(["finished": "[\(good)]", key: raw])
                let store = Store(file: file)
                XCTAssertNil(store.recovery)
                XCTAssertEqual(store.finished.count, 1)
                XCTAssertEqual(store.damaged.count, 1)
                store.settings.weeklyGoal = 5
                store.flushSave()
                XCTAssertTrue(try has(key, raw))
                XCTAssertEqual(Store(file: file).damaged, store.damaged)
            }
        }
        try write(["finished": "[]", "templates": "null"])
        XCTAssertEqual(Store(file: file).damaged, Damaged(), "none is not damage")
    }

    /// The default stands in for one bad setting, whose value stays until another one is chosen.
    func testABadSettingCostsOnlyItself() throws {
        try write(["finished": "[\(good)]", "settings": #"{"unit":"stone","restSeconds":"ninety","weeklyGoal":5,"name":"Sam"}"#])
        var store = Store(file: file)
        XCTAssertEqual(store.settings.unit, .kg)
        XCTAssertEqual(store.settings.restSeconds, 90)
        XCTAssertEqual(store.settings.weeklyGoal, 5)
        XCTAssertEqual(store.settings.name, "Sam")
        XCTAssertEqual(store.damaged.count, 0)
        store.settings.restSeconds = 60
        store.flushSave()
        guard case .object(let s)? = try value("settings") else { return XCTFail("no settings") }
        XCTAssertEqual(s["unit"], .string("stone"))
        XCTAssertEqual(s["restSeconds"], .int(60))
        store = Store(file: file)
        XCTAssertEqual(store.settings.restSeconds, 60)
        XCTAssertEqual(store.settings.weeklyGoal, 5)

        try write(["finished": "[\(good)]", "settings": "3"])
        store = Store(file: file)
        XCTAssertNil(store.recovery)
        XCTAssertEqual(store.settings.unit, .kg)
        XCTAssertFalse(store.snapshot.isWhole)
        XCTAssertEqual(store.finished.count, 1)
        store.templates = [Template(name: "New")]
        store.flushSave()
        XCTAssertEqual(try value("settings"), .int(3), "kept while no setting is changed")
        store.settings.weeklyGoal = 4
        store.flushSave()
        XCTAssertTrue(Store(file: file).snapshot.isWhole)
        XCTAssertEqual(Store(file: file).settings.weeklyGoal, 4)
    }

    /// Choosing the default on purpose repairs a setting, and going away and back doesn't bring the damage back.
    func testChoosingASettingDropsItsDamage() async throws {
        for picks in [[WeightUnit.kg], [.lb, .kg]] {
            try write(["finished": "[]", "settings": #"{"unit":"stone","restSeconds":"ninety"}"#])
            let store = Store(file: file)
            for unit in picks {
                var next = store.settings
                next.unit = unit
                XCTAssertNotEqual(next, store.settings, "Settings sees something to save")
                let ok = await store.changeSettings { $0.unit = unit }
                XCTAssertTrue(ok)
            }
            guard case .object(let s)? = try value("settings") else { return XCTFail("no settings") }
            XCTAssertEqual(s["unit"], .string("kg"))
            XCTAssertEqual(s["restSeconds"], .string("ninety"), "the other one stays")
        }
    }

    /// With its name and log type an exercise goes on working; the entry is written once, as it was.
    func testABadDetailLeavesTheExerciseUsable() async throws {
        let raw = #"{"name":"Sled drag","logType":"duration","cues":"Slow","bodyPart":3,"aliases":["Sled"]}"#
        try write(["finished": "[]", "customExercises": "[\(raw)]"])
        let store = Store(file: file)
        XCTAssertEqual(store.logType("Sled drag"), .duration)
        XCTAssertEqual(store.customExercises.first?.aliases, ["Sled"])
        XCTAssertEqual(store.damaged.count, 0, "nothing to tell")
        XCTAssertFalse(store.snapshot.isWhole)
        let ok = await store.createExercise(ExerciseInfo(name: "Tempo carry", logType: .duration))
        XCTAssertTrue(ok)
        guard case .array(let all)? = try value("customExercises") else { return XCTFail("no exercises") }
        XCTAssertEqual(all.count, 2)
        XCTAssertEqual(all.first, try json(raw))

        try write(["finished": "[]", "customExercises": #"[{"name":"Sled drag","logType":5}]"#])
        let without = Store(file: file)
        XCTAssertEqual(without.damaged.exercises.count, 1)
        XCTAssertTrue(without.damaged.detail.hasSuffix("but some may not show correctly."))
    }

    func testWhatTheSheetSays() {
        XCTAssertEqual(Damaged(templates: [.null]).title, "1 template can’t be opened")
        XCTAssertEqual(Damaged(exercises: [.null, .null]).title, "2 custom exercises can’t be opened")
        XCTAssertEqual(Damaged(workouts: [.null], live: .null).title, "2 workouts can’t be opened")
        XCTAssertTrue(Damaged(live: .null).onlyLive)
        XCTAssertFalse(Damaged(live: .null).detail.contains("One of them"))
    }

    // MARK: Backups

    private let day: TimeInterval = 86_400
    private func date(_ i: Int) -> Date { Date(timeIntervalSinceReferenceDate: 786_898_800 + Double(i) * day) }

    private func goodBackups() throws -> [String] {
        try file.backups().filter { url in
            (try? JSONDecoder().decode(Store.Snapshot.self, from: Data(contentsOf: url))).map { $0.isWhole } ?? false
        }.map(\.lastPathComponent)
    }

    /// Whatever kind is damaged, the newest good copy outlives it; once all is well there are 7 again.
    func testTheLastGoodBackupOutlivesTheDamage() throws {
        let ways = [["finished": "[\(noStart)]"], ["finished": "[]", "active": wrongType], ["finished": "[]", "templates": "[\(badTemplate)]"],
                    ["finished": "[]", "customExercises": "[\(badExercise)]"], ["finished": "[]", "settings": #"{"unit":"stone"}"#]]
        for bad in ways {
            try? FileManager.default.removeItem(at: file.backupsDirectory)
            try write([good])
            for i in 0..<7 { try file.backUpIfNeeded(now: date(i)) }
            let newestGood = try XCTUnwrap(file.backups().first).lastPathComponent
            try write(bad)
            for i in 7..<13 { try file.backUpIfNeeded(now: date(i)) }
            XCTAssertEqual(try file.backups().count, 7, "still one good among the seven")
            for i in 13..<30 { try file.backUpIfNeeded(now: date(i)) }
            XCTAssertEqual(try file.backups().count, 8)
            XCTAssertEqual(try goodBackups(), [newestGood])

            try write([good])
            try file.backUpIfNeeded(now: date(30))
            XCTAssertEqual(try file.backups().count, 7)
            XCTAssertFalse(try file.backups().map(\.lastPathComponent).contains(newestGood))
        }
    }

    /// A copy that can't be read just now may be the good one, so it stays. A folder in its place fails to read.
    func testABackupThatCannotBeReadIsNotDeleted() throws {
        try write([noStart])
        try FileManager.default.createDirectory(at: file.backupsDirectory.appendingPathComponent("again-2020-01-01.json"), withIntermediateDirectories: true)
        for i in 0..<9 { try file.backUpIfNeeded(now: date(i)) }
        XCTAssertEqual(try file.backups().count, 8)
        XCTAssertEqual(try file.backups().last?.lastPathComponent, "again-2020-01-01.json")
    }

    /// Without a new copy nothing is looked at: an eighth put there stays until the next day.
    func testBackupsAreCheckedOnlyWithANewCopy() throws {
        try write([good])
        for i in 0..<7 { try file.backUpIfNeeded(now: date(i)) }
        try Data("old".utf8).write(to: file.backupsDirectory.appendingPathComponent("again-2020-01-01.json"))
        try file.backUpIfNeeded(now: date(6))
        XCTAssertEqual(try file.backups().count, 8)
        try file.backUpIfNeeded(now: date(7))
        XCTAssertEqual(try file.backups().count, 7)
    }

    func testWithoutAGoodBackupThereAreSeven() throws {
        try write([noStart])
        for i in 0..<12 {
            if i == 2 { try Data("garbage".utf8).write(to: file.url) }
            if i == 4 { try write([noStart]) }
            try file.backUpIfNeeded(now: date(i))
        }
        XCTAssertEqual(try file.backups().count, 7)
        XCTAssertEqual(try goodBackups(), [])
    }

    func testExportAndBackupHoldIt() async throws {
        try write([good, noStart], active: wrongType)
        let before = try Data(contentsOf: file.url)
        let store = Store(file: file)
        store.settings.weeklyGoal = 5
        store.flushSave()
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(file.backups().first)), before)

        let urls = try await store.makeExport()
        defer { urls.forEach(ExportFile.remove) }
        let export = try raw(XCTUnwrap(urls.first))
        XCTAssertTrue(export.finished.contains(try json(noStart)))
        XCTAssertEqual(export.active, try json(wrongType))
    }

    /// In a newer file it is not damage but something this build doesn't know: the page that says so.
    func testANewerFileThatCannotBeReadOpensTheRecoveryPage() async throws {
        for finished in ["[\(good),\(noStart)]", "\"a new form\""] {
            let data = Data("{\"schemaVersion\":99,\"finished\":\(finished)}".utf8)
            try data.write(to: file.url)
            let store = Store(file: file)
            XCTAssertEqual(store.recovery, .newer)
            XCTAssertNil(store.storageProblem, "no word of data being shown")
            XCTAssertTrue(try XCTUnwrap(store.readOnlyReason).contains("newer"))
            XCTAssertEqual(store.originalFile, file.url)
            store.settings.weeklyGoal = 5
            store.startEmpty()
            store.flushSave()
            await store.retrySave()
            XCTAssertEqual(store.recovery, .newer)
            XCTAssertEqual(try Data(contentsOf: file.url), data)
        }
    }
}
