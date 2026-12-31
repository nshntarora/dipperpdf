import SwiftUI
import AppKit

/// Loads one page at a time, retaining at most eight rendered pages per document.
struct PDFPreviewView: View {
    let data: Data
    var draft: ToolModel? = nil
    var height: CGFloat = 370
    @State var page = 0
    var caption: String = "Output preview"
    var shortcuts = true
    @State private var zoom = 1.0
    @State private var count = 1
    @State private var images: [Int: PDFPreview] = [:]
    @State private var failure: String?
    @State private var retry = 0

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: DipperTheme.controlRadius).fill(DipperTheme.background)
                if let preview = images[page], let image = NSImage(data: preview.imageData) {
                    GeometryReader { geo in
                        let size = preview.pageSize
                        let scale = min(max(1, geo.size.width - 32) / max(1, size.width),
                                        max(1, geo.size.height - 32) / max(1, size.height)) * zoom
                        ScrollView([.horizontal, .vertical]) {
                            Image(nsImage: image).resizable()
                                .frame(width: size.width * scale, height: size.height * scale)
                                .overlay {
                                    if let draft {
                                        DraftOverlay(model: draft, page: page + 1, scale: scale)
                                    }
                                }
                                .clipped().shadow(color: .black.opacity(0.16), radius: 5, y: 2).padding(16)
                                .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                        }
                    }
                } else if let failure {
                    VStack(spacing: 12) {
                        Label("Preview unavailable", systemImage: "doc.questionmark")
                        Text(failure).font(DipperTheme.captionFont).foregroundStyle(DipperTheme.secondary)
                        Button("Retry preview") { retry += 1 }
                    }.padding()
                } else { ProgressView("Loading preview…") }
            }.frame(height: height)
            HStack {
                Button { page -= 1 } label: { Image(systemName: "chevron.left") }
                    .previewShortcut(.leftArrow, enabled: shortcuts, modifiers: []).disabled(page == 0).accessibilityLabel("Previous preview page")
                Text("Page \(page + 1) of \(count)").monospacedDigit().font(DipperTheme.bodyFont)
                Button { page += 1 } label: { Image(systemName: "chevron.right") }
                    .previewShortcut(.rightArrow, enabled: shortcuts, modifiers: []).disabled(page + 1 >= count).accessibilityLabel("Next preview page")
                Spacer()
                Button { zoom = max(1, zoom - 0.5) } label: { Image(systemName: "minus") }
                    .previewShortcut("-", enabled: shortcuts).accessibilityLabel("Zoom out")
                Button("Fit") { zoom = 1 }.previewShortcut("0", enabled: shortcuts)
                Button { zoom = min(4, zoom + 0.5) } label: { Image(systemName: "plus") }
                    .previewShortcut("=", enabled: shortcuts).accessibilityLabel("Zoom in")
            }.controlSize(.small)
            Text(draft == nil ? caption : draft is RedactModel ? "Original PDF" : "Draft placement · Review the result before saving")
                .font(.caption).foregroundStyle(DipperTheme.secondary)
        }
        .task(id: Request(page: page, retry: retry)) {
            guard images[page] == nil else { return }
            let requestedPage = page
            failure = nil
            do {
                let preview = try await PDFEngine.shared.preview(data, page: requestedPage, width: 960)
                try Task.checkCancellation()
                count = preview.pageCount
                if images.count >= 8 { images = [:] }
                images[requestedPage] = preview
            } catch is CancellationError { }
            catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }

    private struct Request: Equatable { let page: Int; let retry: Int }
}

struct PDFCover: View {
    let file: PDFFile
    var locked = false
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5).fill(DipperTheme.background)
            if let image {
                Image(nsImage: image).resizable().scaledToFit().padding(3)
            } else {
                Image(systemName: locked ? "lock.doc" : "doc.richtext").font(.title2).foregroundStyle(DipperTheme.accent)
            }
        }.frame(width: 44, height: 58)
        .accessibilityHidden(true)
        .task(id: file.id) {
            image = nil
            guard !locked else { return }
            do {
                let preview = try await PDFEngine.shared.preview(file.data, page: 0, width: 100)
                try Task.checkCancellation()
                image = NSImage(data: preview.imageData)
            } catch { /* A cover is supplementary; import errors are handled by the model. */ }
        }
    }
}

private struct DraftOverlay: View {
    @ObservedObject var model: ToolModel
    let page: Int
    let scale: CGFloat

    var body: some View {
        GeometryReader { geo in
            if let settings = (model as? WatermarkModel)?.settings,
               page >= settings.firstPage, page <= settings.lastPage {
                Text(settings.label).font(.system(size: CGFloat(settings.fontSize) * scale, weight: .bold))
                    .foregroundStyle(.black).opacity(settings.opacity).lineLimit(1).minimumScaleFactor(0.05)
                    .rotationEffect(.degrees(-Double(settings.angle)))
                    .position(x: geo.size.width / 2, y: geo.size.height * (settings.position == .center ? 0.5 : settings.position == .top ? 0.2 : 0.8))
            } else if let numbers = (model as? NumberModel)?.settings,
                      page >= numbers.firstPage, page <= numbers.lastPage, numbers.isValid(pageCount: model.files.first?.pageCount ?? 0) {
                Text(String(numbers.startingNumber + (page - numbers.firstPage)))
                    .font(.system(size: CGFloat(numbers.fontSize) * scale)).foregroundStyle(.black)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: numbers.position == .center ? .bottom : numbers.position == .left ? .bottomLeading : .bottomTrailing)
                    .padding(24 * scale)
            } else if let crop = model as? CropModel, crop.canCrop,
                      page >= crop.settings.firstPage, page <= crop.settings.lastPage {
                let s = crop.settings
                let w = geo.size.width
                let h = geo.size.height
                let left = min(w, s.left * scale)
                let top = min(h, s.top * scale)
                let right = max(0, w - s.right * scale)
                let bottom = max(0, h - s.bottom * scale)
                Rectangle().strokeBorder(DipperTheme.accent, lineWidth: 2)
                    .frame(width: max(0, right - left), height: max(0, bottom - top)).offset(x: left, y: top)
                handle(left, h / 2) { update(crop, \.left, $0.x) }
                handle(right, h / 2) { update(crop, \.right, w - $0.x) }
                handle(w / 2, top) { update(crop, \.top, $0.y) }
                handle(w / 2, bottom) { update(crop, \.bottom, h - $0.y) }
            }
        }.coordinateSpace(name: "draftPage")
    }

    private func handle(_ x: CGFloat, _ y: CGFloat, moved: @escaping (CGPoint) -> Void) -> some View {
        Circle().fill(DipperTheme.accent).overlay(Circle().stroke(.white)).frame(width: 12, height: 12)
            .padding(5).contentShape(Rectangle()).position(x: x, y: y)
            .gesture(DragGesture(coordinateSpace: .named("draftPage")).onChanged { moved($0.location) })
            .accessibilityHidden(true)
    }

    private func update(_ crop: CropModel, _ key: WritableKeyPath<CropSettings, Double>, _ distance: CGFloat) {
        var settings = crop.settings
        settings[keyPath: key] = max(0, distance / scale).rounded()
        crop.update(settings)
    }
}

private extension View {
    @ViewBuilder func previewShortcut(_ key: KeyEquivalent, enabled: Bool, modifiers: EventModifiers = .command) -> some View {
        if enabled { keyboardShortcut(key, modifiers: modifiers) } else { self }
    }
}
