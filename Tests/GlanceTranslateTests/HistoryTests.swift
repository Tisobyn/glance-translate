import XCTest
@testable import GlanceTranslate

final class HistoryTests: XCTestCase {
    func testRecordPutsNewestFirst() {
        var h: [HistoryEntry] = []
        _ = h.record(source: "a", result: "A", language: "ru")
        _ = h.record(source: "b", result: "B", language: "ru")
        XCTAssertEqual(h.map(\.source), ["b", "a"])
    }

    func testSameTextAndLanguageMovesToTop() {
        var h: [HistoryEntry] = []
        _ = h.record(source: "a", result: "A", language: "ru")
        _ = h.record(source: "b", result: "B", language: "ru")
        _ = h.record(source: "a", result: "A2", language: "ru")
        XCTAssertEqual(h.map(\.source), ["a", "b"])
        XCTAssertEqual(h.first?.result, "A2")
    }

    func testSameTextOtherLanguageIsKept() {
        var h: [HistoryEntry] = []
        _ = h.record(source: "a", result: "A", language: "ru")
        _ = h.record(source: "a", result: "A", language: "de")
        XCTAssertEqual(h.count, 2)
    }

    func testLimit() {
        var h: [HistoryEntry] = []
        for i in 0..<([HistoryEntry].maxEntries + 20) {
            _ = h.record(source: "s\(i)", result: "r", language: "ru")
        }
        XCTAssertEqual(h.count, [HistoryEntry].maxEntries)
    }

    func testUpdateChangesResult() {
        var h: [HistoryEntry] = []
        let id = h.record(source: "a", result: "A", language: "ru")
        h.update(id: id, result: "shorter")
        XCTAssertEqual(h.first?.result, "shorter")
    }
}

final class SettingsStorageTests: XCTestCase {
    func testOnlyChangedValuesAreSaved() throws {
        let name = "SettingsStorageTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }

        var settings = AppSettings.default
        settings.popupFontSize += 1
        AppSettingsKey.write(settings, to: defaults)

        XCTAssertEqual(defaults.persistentDomain(forName: name)?.keys.sorted(), ["popupFontSize"])
    }
}
