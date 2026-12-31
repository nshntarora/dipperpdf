import SwiftUI
import QuickLook

struct ToolWorkspace<Content: View>: View {
    @AppStorage(FilePanels.showInFinderKey) private var showInFinderAfterSaving = false
    @Environment(\.undoManager) private var undoManager
    @Environment(\.workspaceSession) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var quickLook: URL?
    @State private var showInspector = true
    @State private var targeted = false
    @State private var editing = false
    @State private var resetID = UUID()
    let tool: PDFTool
    @ObservedObject var model: ToolModel
    var canPrepare = true
    var resultDetail: String? = nil
    let prepare: () -> Void
    @ViewBuilder let content: () -> Content

    private var multiple: Bool { tool == .merge || tool == .compare }
    private var visual: Bool { [.watermark, .number, .crop, .redact].contains(tool) }
    private var ready: Bool { !model.preparedOutputs.isEmpty && !editing }
    private var saveTitle: String { tool == .split ? "Save PDFs…" : tool == .text ? "Save Text…" : "Save PDF…" }

    var body: some View {
        VStack(spacing: 0) {
            if model.files.isEmpty {
                ScrollView {
                    VStack(spacing: 28) {
                        HStack { ToolHeader(tool: tool); ToolIllustration(tool: tool) }
                        FileDropZone(multiple: multiple, disabled: model.busy, receive: add)
                    }.padding(32).frame(maxWidth: 740).frame(maxWidth: .infinity)
                }
            } else if ready {
                ScrollView {
                    VStack(spacing: 20) {
                        if let url = model.savedURL {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 48)).foregroundStyle(DipperTheme.success)
                            ToolStatus(model: model).draggable(url)
                            Button("Start Again") { session?.open(tool) }
                        } else {
                            if let metadata = model as? MetadataModel { MetadataChanges(model: metadata) }
                            ToolResultSection(tool: tool, model: model, detail: resultDetail)
                        }
                    }.padding(24).frame(maxWidth: 980).frame(maxWidth: .infinity)
                }
            } else {
                documentBar
                Divider()
                editor.disabled(model.busy)
            }
            if model.savedURL == nil || !ready {
                ToolStatus(model: model)
            }
            Divider()
            actions
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: ready)
        .onAppear {
            model.trackUsage = { [tool] count in
                Analytics.shared.recordFilesProcessed(tool: tool.rawValue, count: count)
            }
            model.undoManager = undoManager
            session?.attach(model, to: tool)
        }
        .onDisappear {
            model.undoManager?.removeAllActions(withTarget: model)
            model.cancel()
        }
        .onChange(of: model.savedURL) { _, url in
            if let url, showInFinderAfterSaving { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        .quickLookPreview($quickLook)
        .overlay {
            if targeted {
                RoundedRectangle(cornerRadius: 12).strokeBorder(DipperTheme.accent, lineWidth: 3).padding(6).allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !model.busy, !ready, !urls.isEmpty, urls.allSatisfy(\.isFileURL) else { return false }
            add(urls)
            return true
        } isTargeted: { targeted = $0 && !model.busy && !ready }
    }

    private func add(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard tool.accepts(urls.count) else { model.error = "Choose one PDF for this tool."; return }
        if !multiple && !model.files.isEmpty && !model.confirmDiscard() { return }
        editing = false
        model.add(urls, multiple: multiple)
    }

    private var documentBar: some View {
        HStack(spacing: 12) {
            if multiple {
                Text("\(model.files.count) files · \(model.files.reduce(0) { $0 + $1.pageCount }) pages").font(.headline)
                Spacer()
            } else if let file = model.files.first {
                FileSummary(file: file, locked: tool == .unlock)
                if tool != .unlock && file.originalURLs.isEmpty {
                    Button { quickLook = file.url } label: { Label("Quick Look", systemImage: "eye").labelStyle(.iconOnly) }
                        .keyboardShortcut(.space, modifiers: []).help("Quick Look original file")
                }
            }
            if tool != .compare || model.files.count < 2 {
                Button(multiple ? "Add PDFs…" : "Replace…") { add(FilePanels.open(multiple: multiple)) }
                    .keyboardShortcut("o")
            }
            if visual {
                Button { showInspector.toggle() } label: { Label("Toggle settings", systemImage: "sidebar.right").labelStyle(.iconOnly) }
                    .help("Toggle settings")
            }
        }.disabled(model.busy).padding(.horizontal, 20).padding(.vertical, 8).background(DipperTheme.surface)
    }

    @ViewBuilder private var editor: some View {
        if visual, let file = model.files.first {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    if geo.size.width >= 740 || !showInspector {
                        PDFPreviewView(data: file.data, draft: model, height: max(220, geo.size.height - 92))
                            .id(file.id).padding(16).frame(maxWidth: .infinity)
                    }
                    if showInspector {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                if geo.size.width < 740 {
                                    PDFPreviewView(data: file.data, draft: model).id(file.id)
                                }
                                content().id(file.id).id(resetID)
                                Button("Reset to Defaults") {
                                    resetID = UUID()
                                    (model as? CropModel)?.update(CropSettings(lastPage: file.pageCount))
                                    (model as? NumberModel)?.update(PageNumberSettings(lastPage: file.pageCount))
                                    (model as? WatermarkModel)?.update(WatermarkSettings(lastPage: file.pageCount))
                                    (model as? RedactModel)?.update(RedactionSettings(lastPage: file.pageCount))
                                }
                            }.padding(12)
                        }.frame(maxWidth: geo.size.width >= 740 ? 392 : .infinity)
                            .background(DipperTheme.surface)
                    }
                }
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if [.compress, .reverse, .repair, .text, .annotations].contains(tool), let file = model.files.first {
                        PDFPreviewView(data: file.data, height: 230, caption: "Original PDF").id(file.id)
                    }
                    content().id(multiple ? nil : model.files.first?.id)
                }.padding(20).frame(maxWidth: [.compress, .unlock, .reverse, .repair].contains(tool) ? 660 : 1200)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var actionTitle: String {
        if let remove = model as? RemoveModel, !remove.selection.isEmpty {
            return "Remove \(remove.selection.count) " + (remove.selection.count == 1 ? "Page" : "Pages")
        }
        if let extract = model as? ExtractModel, !extract.selection.isEmpty {
            return "Extract \(extract.selection.count) " + (extract.selection.count == 1 ? "Page" : "Pages")
        }
        return editing ? "Update Preview" : tool.title
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Link(destination: tool.helpURL) { Label("Help", systemImage: "questionmark.circle") }.help("Open the online guide")
            Spacer()
            if model.busy {
                ProgressView(value: model.progress).frame(width: 110)
                Text(model.stage)
                Button("Cancel", action: model.cancel).keyboardShortcut(.cancelAction)
            } else if ready {
                Button("Edit Settings") { editing = true; showInspector = true }
                if let result = model.result, tool != .text, session != nil {
                    Menu("Continue with") {
                        ForEach(PDFTool.allCases.filter { $0 != .unlock && $0 != tool }) { next in
                            Button(next.title) { session?.open(next, output: result) }
                        }
                    }.fixedSize()
                }
                if model.savedURL == nil {
                    Button(saveTitle, action: model.save).buttonStyle(ToolActionStyle()).keyboardShortcut("s")
                }
            } else if !model.files.isEmpty {
                if let remove = model as? RemoveModel {
                    Text("\(remove.remainingCount) pages will remain").foregroundStyle(DipperTheme.secondary)
                } else if !editing {
                    Text("Your originals stay unchanged.").foregroundStyle(DipperTheme.secondary)
                }
                if editing && !model.preparedOutputs.isEmpty {
                    Button("Back to Review") { editing = false }
                }
                Button(actionTitle) { editing = false; prepare() }
                    .buttonStyle(ToolActionStyle()).keyboardShortcut(.return, modifiers: .command).disabled(!canPrepare)
            }
        }.padding(.horizontal, 20).padding(.vertical, 12).background(DipperTheme.surface)
    }
}

struct ToolSettingsSection<Content: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(DipperTheme.headingFont)
            content()
            if let detail { Text(detail).font(DipperTheme.bodyFont).foregroundStyle(DipperTheme.secondary) }
        }.controlSize(DipperTheme.controlSize).textFieldStyle(.roundedBorder)
            .padding(DipperTheme.surfacePadding).frame(maxWidth: .infinity, alignment: .leading).toolSurface()
    }
}

struct ToolFieldRow<Content: View>: View {
    let label: String
    @ViewBuilder let content: () -> Content
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label).frame(width: 110, alignment: .leading)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct PageRangeFields: View {
    let count: Int
    @Binding var first: Int
    @Binding var last: Int
    var body: some View {
        ToolFieldRow(label: "Page range") {
            VStack(alignment: .leading) {
                Stepper("From \(first)", value: $first, in: 1...count)
                Stepper("To \(last)", value: $last, in: 1...count)
            }
        }
        if first > last {
            Label("The last page must follow the first page.", systemImage: "exclamationmark.triangle")
                .font(DipperTheme.captionFont).foregroundStyle(DipperTheme.warning)
        }
    }
}

struct ToolResultSection: View {
    let tool: PDFTool
    @ObservedObject var model: ToolModel
    var detail: String?
    @State private var selectedOutput = 0
    @State private var original = false

    var body: some View {
        ToolSettingsSection(title: "Review before saving", detail: "Your original files stay unchanged.") {
            if tool == .compress, let file = model.files.first, let output = model.result {
                let ratio = Double(output.data.count) / Double(max(1, file.data.count))
                Text(ratio == 1 ? "Already optimized" : (1 - ratio).formatted(.percent.precision(.fractionLength(0...1))) + " smaller")
                    .font(DipperTheme.displayFont)
                ProgressView(value: ratio).accessibilityLabel("Compressed size relative to original")
                Picker("Compare quality", selection: $original) {
                    Text("Original").tag(true)
                    Text("Compressed").tag(false)
                }.pickerStyle(.segmented)
            }
            if let detail { Text(detail).font(DipperTheme.bodyFont).foregroundStyle(DipperTheme.secondary) }
            if model.preparedOutputs.count > 1 {
                Picker("Output file", selection: $selectedOutput) {
                    ForEach(Array(model.preparedOutputs.enumerated()), id: \.offset) { index, output in
                        Text(output.suggestedName).tag(index)
                    }
                }
            }
            if tool == .split {
                Text("\(model.preparedOutputs.count) PDF \(model.preparedOutputs.count == 1 ? "file" : "files") · Saved together in a new subfolder")
                    .font(DipperTheme.captionFont).foregroundStyle(DipperTheme.secondary)
            }
            if let output = model.preparedOutputs[safe: selectedOutput] {
                HStack {
                    Label(output.suggestedName, systemImage: tool == .text ? "doc.text" : "doc.richtext")
                        .font(.callout.weight(.medium)).textSelection(.enabled)
                        .lineLimit(2).help(output.suggestedName)
                    Spacer()
                    Text(ByteCountFormatter.string(fromByteCount: Int64(output.data.count), countStyle: .file))
                        .font(DipperTheme.captionFont).foregroundStyle(DipperTheme.secondary)
                }
                if tool == .text {
                    Button("Copy Text") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(String(decoding: output.data, as: UTF8.self), forType: .string)
                    }
                    ScrollView {
                        Text(String(decoding: output.data, as: UTF8.self))
                            .font(.system(.body, design: .monospaced)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                    }.frame(height: 340).background(DipperTheme.background, in: RoundedRectangle(cornerRadius: 12))
                } else {
                    PDFPreviewView(data: original ? model.files.first?.data ?? output.data : output.data,
                                   caption: original ? "Original PDF" : "Output preview")
                        .id(original ? -1 : selectedOutput)
                }
            }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

struct ToolChoiceCard<Content: View>: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(title).font(DipperTheme.headingFont)
                    Spacer(minLength: 4)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? DipperTheme.accent : DipperTheme.secondary)
                }
                content()
            }
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading).padding(16)
            .background(selected ? DipperTheme.selection : DipperTheme.surface, in: RoundedRectangle(cornerRadius: DipperTheme.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: DipperTheme.controlRadius)
                .strokeBorder(selected ? DipperTheme.accent : DipperTheme.border, lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: DipperTheme.controlRadius))
        }.buttonStyle(.plain)
            .accessibilityLabel(title).accessibilityValue(selected ? "Selected" : "Not selected")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Keep invalid text visible rather than silently using the last valid numeric value.
struct ToolNumericField<Value: LosslessStringConvertible & Equatable>: View {
    let label: String
    @Binding var value: Value
    let validityChanged: (Bool) -> Void
    @State private var text = ""
    @State private var valid = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(label, text: $text).accessibilityLabel(label)
            if !valid {
                Label("Enter a valid number.", systemImage: "exclamationmark.triangle")
                    .font(DipperTheme.captionFont).foregroundStyle(DipperTheme.warning)
            }
        }
        .onAppear { text = String(value) }
        .onChange(of: text) { _, newValue in
            if let number = Value(newValue.trimmingCharacters(in: .whitespacesAndNewlines)) {
                valid = true
                if value != number { value = number }
            } else { valid = false }
            validityChanged(valid)
        }
        .onChange(of: value) { _, newValue in
            if Value(text) != newValue { text = String(newValue) }
        }
    }
}

#if DEBUG
/// In-memory fixtures for Xcode previews; no files or destination dialogs are needed.
@MainActor
private enum ToolPreviewFixtures {
    static func file() -> PDFFile {
        let bytes = NSMutableData()
        var bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let consumer = CGDataConsumer(data: bytes as CFMutableData)!
        let context = CGContext(consumer: consumer, mediaBox: &bounds, nil)!
        for _ in 0..<3 {
            context.beginPDFPage(nil)
            context.setFillColor(NSColor.systemBrown.cgColor)
            context.fill(CGRect(x: 48, y: 640, width: 280, height: 24))
            for line in 0..<8 { context.fill(CGRect(x: 48, y: 600 - line * 28, width: 440, height: 6)) }
            context.endPDFPage()
        }
        context.closePDF()
        return PDFFile(url: URL(fileURLWithPath: "/tmp/Example document.pdf"), data: bytes as Data, pageCount: 3)
    }
}

#Preview("Numbering · generated fixture") {
    let model = NumberModel()
    model.files = [ToolPreviewFixtures.file()]
    return NumberView(model: model).frame(width: 740, height: 650)
        .background(DipperTheme.background).tint(DipperTheme.accent).foregroundStyle(DipperTheme.ink)
}

#Preview("Redaction · generated fixture") {
    let model = RedactModel()
    model.files = [ToolPreviewFixtures.file()]
    return RedactView(model: model).frame(width: 740, height: 650)
        .background(DipperTheme.background).tint(DipperTheme.accent).foregroundStyle(DipperTheme.ink)
}

#Preview("Compare · generated fixtures") {
    let model = CompareModel()
    model.files = [ToolPreviewFixtures.file(), ToolPreviewFixtures.file()]
    return CompareView(model: model).frame(width: 740, height: 650)
        .background(DipperTheme.background).tint(DipperTheme.accent).foregroundStyle(DipperTheme.ink)
}

#Preview("Split · generated fixture") {
    let model = SplitModel()
    model.files = [ToolPreviewFixtures.file()]
    return SplitView(model: model).frame(width: 740, height: 650)
        .background(DipperTheme.background).tint(DipperTheme.accent).foregroundStyle(DipperTheme.ink)
}

#Preview("Repair · generated fixture") {
    let model = RepairModel()
    model.files = [ToolPreviewFixtures.file()]
    return RepairView(model: model).frame(width: 740, height: 650)
        .background(DipperTheme.background).tint(DipperTheme.accent).foregroundStyle(DipperTheme.ink)
}

#endif
