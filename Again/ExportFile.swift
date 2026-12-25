import SwiftUI

/// The JSON files handed to the share sheet. Each gets a folder of its own in the temporary
/// directory, removed when the share sheet has gone.
enum ExportFile {
    #if DEBUG
    /// Makes the next exports fail (-failExport 1), to look at the failure sheet.
    @MainActor static var failures: Int = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-failExport"), i + 1 < args.count else { return 0 }
        return Int(args[i + 1]) ?? 0
    }()
    #endif

    static func write(_ snap: Store.Snapshot, in parent: URL = FileManager.default.temporaryDirectory, now: Date = .now) throws -> URL {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        let data = try enc.encode(snap)
        return try place(named: "Again workouts \(day(now)).json", in: parent) { try data.write(to: $0, options: .atomic) }
    }

    /// The bytes of a save file from a newer app, untouched. Named apart from a normal export: it keeps
    /// the save file's own form, with dates as seconds.
    static func writeOriginal(_ data: Data, in parent: URL = FileManager.default.temporaryDirectory, now: Date = .now) throws -> URL {
        try place(named: "Again original data \(day(now)).json", in: parent) { try data.write(to: $0, options: .atomic) }
    }

    /// The original, and what is in memory as a second file when that is no longer the same.
    static func write(original: Data, and now: Store.Snapshot, in parent: URL = FileManager.default.temporaryDirectory) throws -> [URL] {
        // What the app showed at launch; nothing at all when it could not read the newer file.
        let was = (try? JSONDecoder().decode(Store.Snapshot.self, from: original))
            ?? Store.Snapshot(finished: [], active: nil, settings: Settings(), templates: [], customExercises: [])
        let first = try writeOriginal(original, in: parent)
        guard now.active != was.active || now.settings != was.settings || now.finished != was.finished
                || now.templates != was.templates || now.customExercises != was.customExercises else { return [first] }
        do { return [first, try write(now, in: parent)] } catch {
            remove(first)
            throw error
        }
    }

    private static func day(_ now: Date) -> String {
        now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }

    /// A copy to share, so that nothing outside the app ever touches the original.
    static func copy(_ original: URL, in parent: URL = FileManager.default.temporaryDirectory) throws -> URL {
        try place(named: original.lastPathComponent, in: parent) { try FileManager.default.copyItem(at: original, to: $0) }
    }

    static func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    private static func place(named name: String, in parent: URL, _ write: (URL) throws -> Void) throws -> URL {
        let folder = parent.appendingPathComponent("export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let url = folder.appendingPathComponent(name)
        do { try write(url) } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        return url
    }
}

extension Store {
    /// Every workout, template and setting as they are now, in a temporary file. When the save file is
    /// from a newer app, that file byte for byte comes first, with everything this app doesn't know.
    /// What changed in this run is saved nowhere, so then it goes along as a normal export.
    func makeExport() async throws -> [URL] {
        #if DEBUG
        if ExportFile.failures > 0 { ExportFile.failures -= 1; throw CocoaError(.fileWriteOutOfSpace) }
        #endif
        let snap = snapshot, file = file
        if readOnlyReason != nil, recovery == nil {
            return try await Task.detached(priority: .userInitiated) {
                try ExportFile.write(original: Data(contentsOf: file.url), and: snap)
            }.value
        }
        return try await Task.detached(priority: .userInitiated) { [try ExportFile.write(snap)] }.value
    }
}

/// How the system's share sheet ended.
enum ShareOutcome: Equatable {
    /// The system says the action completed. Not that anybody received the file.
    case completed
    case cancelled, failed

    init(completed: Bool, error: Error?) {
        self = error != nil ? .failed : completed ? .completed : .cancelled
    }
}

/// The files of one export being shared, together in one share sheet.
struct SharedFiles {
    let urls: [URL]
}

extension View {
    /// Opens the system's share sheet for temporary files, removes them afterwards, and tells
    /// how it ended. Swiping the sheet away counts as cancelled.
    func shareSheet(_ files: Binding<SharedFiles?>, ended: @escaping (ShareOutcome) -> Void) -> some View {
        modifier(ShareSheet(files: files, ended: ended))
    }
}

private struct ShareSheet: ViewModifier {
    @Binding var files: SharedFiles?
    let ended: (ShareOutcome) -> Void

    func body(content: Content) -> some View {
        content.background(Presenter(files: files) { how in
            files?.urls.forEach(ExportFile.remove)
            files = nil
            ended(how)
        })
    }

    /// Presented by UIKit rather than inside a SwiftUI sheet: it sizes itself, and its handler is
    /// called however it is closed.
    private struct Presenter: UIViewControllerRepresentable {
        let files: SharedFiles?
        let ended: (ShareOutcome) -> Void

        /// The files already handed over: this view updates more than once while the sheet comes up.
        final class Coordinator { var shown: [URL]? }

        func makeCoordinator() -> Coordinator { Coordinator() }
        func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

        func updateUIViewController(_ host: UIViewController, context: Context) {
            guard let files, context.coordinator.shown != files.urls else { return }
            context.coordinator.shown = files.urls
            let vc = UIActivityViewController(activityItems: files.urls, applicationActivities: nil)
            vc.completionWithItemsHandler = { [weak vc] _, completed, _, error in
                let how = ShareOutcome(completed: completed, error: error)
                // Still up after an action inside it was cancelled: close it, then say so.
                if let vc, vc.presentingViewController != nil, !vc.isBeingDismissed {
                    vc.dismiss(animated: true) { ended(how) }
                } else {
                    ended(how)
                }
            }
            vc.popoverPresentationController?.sourceView = host.view
            // Not during a SwiftUI update.
            DispatchQueue.main.async { host.present(vc, animated: true) }
        }
    }
}
