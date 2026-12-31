import SwiftUI

@MainActor
class ToolModel: ObservableObject {
    weak var undoManager: UndoManager?
    @Published var files: [PDFFile] = []
    @Published var result: PDFResult? {
        didSet {
            if result == nil { savedURL = nil; status = nil }
        }
    }
    @Published var savedURL: URL?
    var preparedOutputs: [PDFResult] { result.map { [$0] } ?? [] }
    @Published var stage = "Working locally…"
    @Published var busy = false
    @Published var progress = 0.0
    @Published var error: String?
    @Published var status: String?
    enum Operation { case prepare, load, save }
    var trackUsage: (Int) -> Void = { _ in }
    private var job: Task<Void, Never>?
    let saveDestination: @MainActor (String) -> URL?

    init(saveDestination: @escaping @MainActor (String) -> URL? = { FilePanels.save(name: $0) }) {
        self.saveDestination = saveDestination
    }

    /// Await the current operation without polling observable state.
    func waitForCompletion() async { await job?.value }

    func invalidateResult() { result = nil; savedURL = nil; status = nil }

    func run(stage: String = "Preparing result…", kind: Operation = .prepare, _ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        self.stage = stage
        busy = true
        progress = 0
        error = nil
        status = nil
        savedURL = nil
        let inputCount = files.count
        job = Task {
            defer { busy = false; job = nil }
            do {
                try await operation()
                if Task.isCancelled { return }
                if kind == .prepare, inputCount > 0, !self.preparedOutputs.isEmpty {
                    self.trackUsage(inputCount)
                }
            }
            catch is CancellationError { status = "Cancelled. Your originals are unchanged." }
            catch { self.error = error.localizedDescription }
        }
    }

    func confirmDiscard() -> Bool {
        guard savedURL == nil, !preparedOutputs.isEmpty || files.contains(where: { !$0.originalURLs.isEmpty }) ||
            (self as? RotateModel)?.hasChanges == true || (self is MergeModel && files.count > 1) else { return true }
        let alert = NSAlert()
        alert.messageText = "Discard unsaved changes?"
        alert.informativeText = "Your original files will stay unchanged."
        alert.addButton(withTitle: "Keep Working")
        alert.addButton(withTitle: "Discard Changes")
        return alert.runModal() == .alertSecondButtonReturn
    }

    func cancel() { job?.cancel() }

    func add(_ urls: [URL], multiple: Bool) {
        guard !urls.isEmpty else { return }
        run(stage: "Loading PDFs…", kind: .load) {
            var loaded: [PDFFile] = []
            var failures: [String] = []
            for url in multiple ? urls : Array(urls.prefix(1)) {
                do { loaded.append(try await self.loadFile(url)) }
                catch is CancellationError { throw CancellationError() }
                catch { failures.append("\(url.lastPathComponent): \(error.localizedDescription)") }
            }
            try Task.checkCancellation()
            if !loaded.isEmpty {
                self.undoManager?.removeAllActions(withTarget: self)
                self.files = multiple ? self.files + loaded : loaded
                self.invalidateResult()
                try await self.inputsChanged()
            }
            if !failures.isEmpty { self.error = failures.joined(separator: "\n\n") }
        }
    }

    func continueWith(_ output: PDFResult, sources: [URL]) {
        run(stage: "Opening PDF…", kind: .load) {
            let url = URL(fileURLWithPath: "/").appendingPathComponent(output.suggestedName)
            let file = try await PDFEngine.shared.snapshot(output.data, url: url, sources: sources)
            try Task.checkCancellation()
            self.files = [file]
            self.invalidateResult()
            try await self.inputsChanged()
        }
    }

    func loadFile(_ url: URL) async throws -> PDFFile {
        try await PDFEngine.shared.load(url)
    }

    func inputsChanged() async throws { }

    func report(_ value: Double) { progress = value }

    func save() {
        guard !busy, let result, let url = saveDestination(result.suggestedName) else { return }
        let sources = files.flatMap(\.sources)
        run(stage: "Saving…", kind: .save) {
            try await PDFEngine.shared.save(result, to: url, sources: sources)
            self.report(1)
            self.savedURL = url
            self.status = "Saved \(url.lastPathComponent)."
        }
    }
}
