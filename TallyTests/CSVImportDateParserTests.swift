import XCTest
@testable import Tally

final class CSVImportDateParserTests: XCTestCase {
    private let pacific = CSVImportDateParser(sourceTimeZone: TimeZone(identifier: "America/Los_Angeles"))
    private let unspecified = CSVImportDateParser(sourceTimeZone: nil)

    func testLegacyFormatsAndSeasonalOffsets() throws {
        let midnight = try unspecified.parse("2024-01-03T08:00:00Z")
        for input in ["2024-01-03", "2024-01-03 00:00", "2024-01-03 00:00:00", "2024-01-03T00:00:00"] {
            XCTAssertEqual(try pacific.parse(input), midnight)
        }
        XCTAssertEqual(try pacific.parse("2024-07-03 20:15:45"),
                       try unspecified.parse("2024-07-04T03:15:45Z"))
    }

    func testSourceZoneMustBeChosenAndCanChangeBetweenFiles() throws {
        let text = "2024-01-03 08:30"
        XCTAssertThrowsError(try unspecified.parse(text)) {
            XCTAssertEqual($0 as? CSVImportDateParser.Failure, .sourceTimeZoneRequired)
        }
        let tokyo = CSVImportDateParser(sourceTimeZone: TimeZone(identifier: "Asia/Tokyo"))
        XCTAssertEqual(try pacific.parse(text).timeIntervalSince(tokyo.parse(text)), 17 * 3600)
        XCTAssertEqual(try tokyo.parse(text), try unspecified.parse("2024-01-02T23:30Z"))
    }

    func testRepeatedHourRequiresExplicitOffset() throws {
        XCTAssertThrowsError(try pacific.parse("2024-11-03 01:30")) {
            XCTAssertEqual($0 as? CSVImportDateParser.Failure, .ambiguousLocalTime)
        }
        let first = try pacific.parse("2024-11-03T01:30:00-07:00")
        let last = try pacific.parse("2024-11-03T01:30:00-08:00")
        XCTAssertEqual(last.timeIntervalSince(first), 3600)
        XCTAssertEqual(first, try unspecified.parse("2024-11-03 08:30Z"))
    }

    func testRejectsInvalidAndUnknownRows() {
        for text in ["2023-02-29", "2024-02-30", "2024-13-01", "2024-00-10", "2024-01-00",
                     "2024-01-01 24:00", "2024-01-01 10:60", "2024-01-01 10:20:60", "1500-02-29",
                     "2024-01-01 10:20+01:61", "2024-01-01 10:20+23:00", "2024-01-01 10:20+0100",
                     "2024-01-01 10:20 PST", "2024-01-01 10:20 +01:00", "2024-01-01Z",
                     "2024-1-3", "01/03/2024", "2024-01-01 10:20:00.5", "２０２４-01-01", ""] {
            assertFailure(.invalidDate, pacific, text)
            assertFailure(.invalidDate, unspecified, text)
        }
    }

    func testSkippedTimesAreRejected() {
        assertFailure(.nonexistentLocalTime, pacific, "2024-03-10 02:30")
        assertFailure(.nonexistentLocalTime, parser("Europe/London"), "2024-03-31 01:30")
        // Samoa dropped the whole of 30 December 2011.
        assertFailure(.nonexistentLocalTime, parser("Pacific/Apia"), "2011-12-30 12:00")
        assertFailure(.nonexistentLocalTime, parser("Pacific/Apia"), "2011-12-30")
    }

    func testHalfHourChangeIsStillCaught() {
        assertFailure(.ambiguousLocalTime, parser("Australia/Lord_Howe"), "2024-04-07 01:45")
        assertFailure(.nonexistentLocalTime, parser("Australia/Lord_Howe"), "2024-10-06 02:15")
    }

    func testDateAloneSurvivesASkippedOrRepeatedMidnight() throws {
        XCTAssertEqual(try parser("America/Santiago").parse("2024-09-08"),
                       try unspecified.parse("2024-09-08T04:00Z"))
        XCTAssertEqual(try parser("America/Havana").parse("2024-11-03"),
                       try unspecified.parse("2024-11-03T04:00Z"))
        assertFailure(.sourceTimeZoneRequired, unspecified, "2024-09-08")
    }

    func testSurroundingWhitespaceIsIgnored() throws {
        XCTAssertEqual(try unspecified.parse(" \t2024-01-03T08:00:00+00:00\r\n"),
                       try unspecified.parse("2024-01-03 08:00Z"))
        XCTAssertEqual(try unspecified.parse("2024-01-03 13:45+05:45"),
                       try unspecified.parse("2024-01-03 08:00Z"))
    }

    func testResultIsAGregorianAbsoluteTime() throws {
        XCTAssertEqual(try unspecified.parse("2024-01-01T00:00:00Z").timeIntervalSince1970,
                       1_704_067_200)
    }

    func testYearLimitDependsOnAnExplicitOffset() throws {
        let before = try unspecified.parse("1969-12-31T23:30Z")
        XCTAssertEqual(before, try unspecified.parse("1970-01-01T00:30+01:00"))
        XCTAssertEqual(before.timeIntervalSince1970, -1800)
        assertFailure(.invalidDate, pacific, "1969-12-31 23:30")
        assertFailure(.invalidDate, unspecified, "1582-12-31T23:30Z")
    }

    private func parser(_ identifier: String) -> CSVImportDateParser {
        CSVImportDateParser(sourceTimeZone: TimeZone(identifier: identifier)!)
    }

    private func assertFailure(_ expected: CSVImportDateParser.Failure, _ parser: CSVImportDateParser,
                               _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try parser.parse(text), text, file: file, line: line) {
            XCTAssertEqual($0 as? CSVImportDateParser.Failure, expected, text, file: file, line: line)
        }
    }
}
