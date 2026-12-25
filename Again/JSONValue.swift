import Foundation

/// A piece of JSON kept as it was read, to write back what this build can't make sense of.
enum JSONValue: Codable, Hashable, Sendable {
    case null, bool(Bool), int(Int64), decimal(Decimal), double(Double), string(String)
    case array([JSONValue]), object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Int64.self) { self = .int(v) }
        // Decimal before Double: it keeps every digit. Double is only for what is too big for it.
        else if let v = try? c.decode(Decimal.self), v.isFinite { self = .decimal(v) }
        else if let v = try? c.decode(Double.self) { self = .double(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        // Anything left fails the whole file, which is then kept as it is: better than a changed value.
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .int(let v): try c.encode(v)
        case .decimal(let v): try c.encode(v)
        case .double(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
}

/// An entry of the save file, or its JSON when it can't be read as one (a workout without a start, a
/// wrong type).
enum SavedEntry<T: Decodable>: Decodable {
    case fine(T), damaged(JSONValue)

    init(from decoder: Decoder) throws {
        if let v = try? T(from: decoder) { self = .fine(v) } else { self = .damaged(try JSONValue(from: decoder)) }
    }
}

extension Array where Element: Decodable {
    /// The entries that can be read; the others go to `damaged`.
    init(_ all: [SavedEntry<Element>], damaged: inout [JSONValue]) {
        self = []
        for e in all {
            switch e {
            case .fine(let v): append(v)
            case .damaged(let raw): damaged.append(raw)
            }
        }
    }
}

/// Entries of the save file that can't be read, as they stand there. They have no keys of their own: every
/// write puts them back where they came from, so a build that can read them simply finds them there.
/// (`Settings` and `ExerciseInfo` keep what is damaged inside them themselves.)
struct Damaged: Equatable, Sendable {
    var workouts: [JSONValue] = []
    /// From `active`. Among the workouts while another one is live.
    var live: JSONValue?
    var templates: [JSONValue] = []
    var exercises: [JSONValue] = []

    var workoutCount: Int { workouts.count + (live == nil ? 0 : 1) }
    var count: Int { workoutCount + templates.count + exercises.count }
}
