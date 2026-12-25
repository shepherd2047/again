import Foundation

/// Reads the timestamps of an imported CSV. The phone's current zone and region settings are never
/// consulted: a row without an offset is read in the zone the caller supplies, or not at all.
/// Make one parser per file, with the zone the user confirmed for that file.
/// See "Importing timestamps" in docs/data-rules.md.
struct CSVImportDateParser {
    enum Failure: Error, Equatable {
        /// The row has no offset and no source zone was supplied.
        case sourceTimeZoneRequired
        /// Unknown format, or a date or time that does not exist on any calendar.
        case invalidDate
        /// The clock skipped this time in the source zone (spring forward).
        case nonexistentLocalTime
        /// The clock showed this time twice in the source zone (fall back).
        case ambiguousLocalTime
    }

    private let sourceTimeZone: TimeZone?

    init(sourceTimeZone: TimeZone?) {
        self.sourceTimeZone = sourceTimeZone
    }

    /// Accepts `yyyy-MM-dd`, optionally followed by a space or `T`, `HH:mm` or `HH:mm:ss`, and then
    /// `Z` or `±HH:mm`. A date alone means the start of that day.
    func parse(_ value: String) throws -> Date {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let format = #/([0-9]{4})-([0-9]{2})-([0-9]{2})(?:[ T]([0-9]{2}):([0-9]{2})(?::([0-9]{2}))?(Z|[+-][0-9]{2}:[0-9]{2})?)?/#
        guard let match = text.wholeMatch(of: format) else { throw Failure.invalidDate }
        let (_, year, month, day, hour, minute, second, offset) = match.output

        guard let year = Int(year), let month = Int(month), let day = Int(day),
              let h = Int(hour ?? "00"), let m = Int(minute ?? "00"), let s = Int(second ?? "00"),
              // Without an offset, zone history before 1970 is unreliable. An offset needs no zone,
              // but 1583 is the first full Gregorian year; before it the calendar turns Julian.
              year >= (offset == nil ? 1970 : 1583) else { throw Failure.invalidDate }

        // The wall-clock reading as if it were UTC. Calendar rolls impossible values over
        // (Feb 30 becomes Mar 1), so they have to survive the round trip.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let parts = DateComponents(year: year, month: month, day: day, hour: h, minute: m, second: s)
        guard let wall = utc.date(from: parts),
              utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: wall) == parts
        else { throw Failure.invalidDate }

        if let offset { return wall.addingTimeInterval(-TimeInterval(try seconds(offset))) }
        guard let zone = sourceTimeZone else { throw Failure.sourceTimeZoneRequired }

        // Try every offset the zone uses within two days of this reading; one is right if the zone
        // really had it at the resulting instant. None means a gap, two mean a repeated time.
        // (Calendar's repeated-time search misses half-hour changes such as Lord Howe's.)
        let candidates = Set((-2...2).map {
            zone.secondsFromGMT(for: wall.addingTimeInterval(TimeInterval($0) * 86_400))
        }).map { (offset: $0, instant: wall.addingTimeInterval(-TimeInterval($0))) }
        let matches = candidates
            .filter { zone.secondsFromGMT(for: $0.instant) == $0.offset }
            .map(\.instant).sorted()

        if hour == nil {
            // A date is a day, not a clock reading: a skipped or repeated midnight doesn't matter.
            if let first = matches.first { return first }
            var local = utc
            local.timeZone = zone
            guard let start = candidates.map(\.instant).max(),
                  local.component(.day, from: start) == day else {
                throw Failure.nonexistentLocalTime  // the zone skipped the whole day
            }
            return start
        }
        guard let instant = matches.first else { throw Failure.nonexistentLocalTime }
        guard matches.count == 1 else { throw Failure.ambiguousLocalTime }
        return instant
    }

    private func seconds(_ offset: Substring) throws -> Int {
        if offset == "Z" { return 0 }
        guard let hours = Int(offset.dropFirst().prefix(2)),
              let minutes = Int(offset.suffix(2)), minutes < 60,
              hours * 60 + minutes <= 18 * 60 else { throw Failure.invalidDate }
        return (offset.first == "-" ? -1 : 1) * (hours * 3600 + minutes * 60)
    }
}
