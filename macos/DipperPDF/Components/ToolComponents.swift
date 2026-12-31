import SwiftUI
import AppKit

struct FileSummary: View {
    let file: PDFFile
    var locked = false
    var body: some View {
        HStack(spacing: 12) {
            PDFCover(file: file, locked: locked)
            VStack(alignment: .leading, spacing: 4) {
                Text(file.name).font(DipperTheme.headingFont).lineLimit(1).help(file.name)
                Text(locked ? "Encrypted PDF · \(file.size)" : "\(file.pageCount) \(file.pageCount == 1 ? "page" : "pages") · \(file.size)")
                    .font(DipperTheme.bodyFont).foregroundStyle(DipperTheme.secondary)
            }
            Spacer()
        }
    }
}

struct ToolHeader: View {
    let tool: PDFTool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tool.title).font(DipperTheme.titleFont).tracking(-0.9)
            Text(tool.subtitle).font(DipperTheme.sans(16)).foregroundStyle(DipperTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ToolStatus: View {
    @ObservedObject var model: ToolModel
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let url = model.savedURL {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2).foregroundStyle(DipperTheme.success)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Saved successfully").font(DipperTheme.headingFont)
                        Text(url.lastPathComponent).font(.callout.weight(.medium))
                            .textSelection(.enabled)
                        Text(url.deletingLastPathComponent().path).font(DipperTheme.captionFont).foregroundStyle(DipperTheme.secondary)
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button("Open") { NSWorkspace.shared.open(url) }
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }.controlSize(DipperTheme.controlSize)
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading).toolSurface()
                    .accessibilityAddTraits(.updatesFrequently)
            } else if let status = model.status {
                Label(status, systemImage: "info.circle").foregroundStyle(DipperTheme.secondary)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .alert("Unable to complete this step", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
        } message: { Text(model.error ?? "") }
    }
}

// A shared surface keeps file summaries, settings, and results visually related.
extension View {
    func toolSurface() -> some View {
        self.background(DipperTheme.surface, in: RoundedRectangle(cornerRadius: DipperTheme.radius))
            .overlay(RoundedRectangle(cornerRadius: DipperTheme.radius).strokeBorder(DipperTheme.border, lineWidth: 1))
    }
}

struct ToolActionStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DipperTheme.actionFont)
            .padding(.horizontal, 16)
            .frame(minWidth: 110, minHeight: 36)
            .foregroundStyle(prominent ? DipperTheme.background : DipperTheme.ink)
            .background(prominent ? DipperTheme.accent : DipperTheme.surface, in: RoundedRectangle(cornerRadius: DipperTheme.controlRadius))
            .overlay(RoundedRectangle(cornerRadius: DipperTheme.controlRadius).strokeBorder(prominent ? DipperTheme.accent : DipperTheme.border, lineWidth: 1))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: DipperTheme.controlRadius))
    }
}
