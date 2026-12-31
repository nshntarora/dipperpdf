import SwiftUI

/// Register each tool's identity and destination here; processing stays in its module.
enum PDFTool: String, CaseIterable, Identifiable {
    case compress, merge, rotate, remove, extract, split, number, reverse, metadata, text, watermark, crop, annotations, unlock, repair, compare, redact
    static let homeGroups: [(title: String, tools: [PDFTool])] = [
        (title: "Organize Pages", tools: [.merge, .split, .extract, .remove, .rotate, .reverse]),
        (title: "Edit PDF", tools: [.crop, .number, .watermark, .annotations, .metadata]),
        (title: "File Tools", tools: [.compress, .text, .compare, .repair]),
        (title: "Privacy", tools: [.unlock, .redact]),
    ]

    var id: String { rawValue }
    var helpURL: URL {
        let slug = (self == .metadata ? "Edit PDF Metadata" : title).lowercased().replacingOccurrences(of: " ", with: "-")
        return URL(string: "https://dipperpdf.com/docs/")!.appendingPathComponent(slug)
    }

    @MainActor var icon: Image {
        self == .redact ? Image(nsImage: DipperToolArtwork.redactIcon) : Image(systemName: symbol)
    }
    var title: String { switch self { case .redact: "Redact PDF"; case .compare: "Compare PDF"; case .repair: "Repair PDF"; case .unlock: "Unlock PDF"; case .annotations: "Remove Annotations"; case .crop: "Crop PDF"; case .watermark: "Add Watermark"; case .compress: "Compress PDF"; case .merge: "Merge PDFs"; case .rotate: "Rotate PDF"; case .remove: "Remove Pages"; case .split: "Split PDF"; case .extract: "Extract Pages"; case .number: "Add Page Numbers"; case .reverse: "Reverse Pages"; case .text: "Extract Text"; case .metadata: "Edit Document Details" } }
    var symbol: String { switch self { case .redact: "rectangle"; case .compare: "doc.text.magnifyingglass"; case .repair: "wrench.and.screwdriver"; case .unlock: "lock.open"; case .annotations: "eraser"; case .crop: "crop"; case .watermark: "text.badge.plus"; case .compress: "arrow.down.right.and.arrow.up.left"; case .merge: "doc.on.doc"; case .rotate: "rotate.right"; case .remove: "minus.circle"; case .split: "rectangle.split.2x1"; case .extract: "doc.on.doc.fill"; case .number: "number"; case .reverse: "arrow.up.arrow.down"; case .text: "doc.text"; case .metadata: "info.circle" } }
    var subtitle: String { switch self { case .redact: "Find sensitive text and remove it."; case .compare: "Find added and removed text."; case .repair: "Rebuild a readable PDF copy."; case .unlock: "Save a copy without a password."; case .annotations: "Clear comments and review markup."; case .crop: "Trim the visible edges of your pages."; case .watermark: "Mark your pages with a message."; case .compress: "Reduce the size of a PDF."; case .merge: "Combine multiple PDFs into one."; case .rotate: "Rotate individual pages or the entire PDF."; case .remove: "Delete unwanted pages."; case .split: "Divide a document into smaller PDFs."; case .extract: "Save chosen pages as a new PDF."; case .number: "Give every page a number."; case .reverse: "Put the last page first."; case .text: "Save your document’s selectable text."; case .metadata: "Update your document’s details." } }
    @MainActor @ViewBuilder var destination: some View {
        switch self { case .compress: CompressView(); case .merge: MergeView(); case .rotate: RotateView(); case .remove: RemoveView(); case .split: SplitView(); case .extract: ExtractView(); case .number: NumberView(); case .reverse: ReverseView(); case .text: TextView(); case .metadata: MetadataView(); case .watermark: WatermarkView(); case .crop: CropView(); case .annotations: AnnotationsView(); case .unlock: UnlockView(); case .repair: RepairView(); case .compare: CompareView(); case .redact: RedactView() }
    }
}

extension PDFTool {
    static let common: [PDFTool] = [.compress, .merge, .split, .extract, .remove, .rotate]

    func accepts(_ count: Int) -> Bool {
        count <= 1 || self == .merge || (self == .compare && count == 2)
    }

    func matches(_ query: String) -> Bool {
        let aliases: [Self: String] = [
            .compress: "make smaller shrink email", .merge: "combine join files",
            .remove: "delete a page", .extract: "save a few pages keep",
            .rotate: "turn sideways", .redact: "hide information censor",
            .unlock: "remove password", .metadata: "metadata author title",
            .annotations: "comments highlights", .number: "pagination"
        ]
        let terms = title + " " + subtitle + " " + (aliases[self] ?? "")
        return query.split(whereSeparator: \.isWhitespace).allSatisfy { terms.localizedCaseInsensitiveContains(String($0)) }
    }
}
