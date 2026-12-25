import Foundation
import os

/// What the app was called before it became Again. The owner's phone holds workouts, daily copies,
/// files set aside and maybe a rest reminder under these names, so they are still looked for. The only
/// place in the app that spells them. Nothing new gets one of these names.
enum LegacyNames {
    static let saveFile = "tally.json"
    static let backupPrefix = "tally-"
    static let unreadablePrefix = "tally-unreadable-"
    static let restNotification = "tally.rest"
}

extension SaveFile {
    /// Where this run reads and writes: `again.json`. The old file only while it is all there is, that is
    /// until `carryOver` has renamed it, and for the whole run when that fails: its history must never
    /// look like a first launch.
    var url: URL {
        let current = directory.appendingPathComponent(Self.fileName)
        let old = directory.appendingPathComponent(LegacyNames.saveFile)
        let fm = FileManager.default
        guard !fm.fileExists(atPath: current.path), fm.fileExists(atPath: old.path),
              // A file of ours that was set aside is newer than anything under the old name, and still
              // waits for an answer.
              !contents(of: directory).contains(where: { $0.lastPathComponent.hasPrefix(Self.unreadablePrefix) })
        else { return current }
        return old
    }

    /// Gives the old save file its new name, before anything reads or writes it. One rename in the same
    /// folder: the bytes don't change, and an interruption leaves it under one name or the other. Does
    /// nothing when `again.json` is already there; the old file then stays as it is.
    func carryOver() {
        let old = url
        guard old.lastPathComponent == LegacyNames.saveFile else { return }
        do {
            try FileManager.default.moveItem(at: old, to: directory.appendingPathComponent(Self.fileName))
        } catch {
            Logger(subsystem: "app.again", category: "store")
                .error("old save file not renamed, used as it is: \(String(describing: error), privacy: .public)")
        }
    }
}
