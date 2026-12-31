import SwiftUI

struct CompressView: View {
    @AppStorage("compressionLevel") private var preferredLevel = CompressionLevel.balanced.rawValue
    @StateObject private var model: CompressModel
    init(model: CompressModel = CompressModel()) { _model = StateObject(wrappedValue: model) }
    var body: some View {
        ToolWorkspace(tool: .compress, model: model, resultDetail: summary, prepare: model.compress) {
            compressionSettings
                .onChange(of: model.level) { _, level in preferredLevel = level.rawValue }
        }.onAppear {
            if model.files.isEmpty { model.level = CompressionLevel(rawValue: preferredLevel) ?? .balanced }
        }
    }

    private var summary: String? {
        guard let file = model.files.first, let result = model.result else { return nil }
        let size = ByteCountFormatter.string(fromByteCount: Int64(result.data.count), countStyle: .file)
        return "Original: \(file.size) · Compressed: \(size) · \(model.savings)" +
            (result.data.count == file.data.count ? "\nThis PDF is already compact at this level. The result keeps its original quality and size." : "")
    }

    private var compressionSettings: some View {
        ToolSettingsSection(title: "Compression level") {
            Picker("Compression level", selection: $model.level) {
                Text("Better quality").tag(CompressionLevel.light)
                Text("Balanced").tag(CompressionLevel.balanced)
                Text("Smaller file").tag(CompressionLevel.strong)
            }.labelsHidden().pickerStyle(.segmented)
            Text(optionDetail(model.level)).foregroundStyle(DipperTheme.secondary)
            DisclosureGroup("Technical details") {
                Text(model.level.detail)
                Text("Image compression can lose detail. Optimized PDFs may stay the same size.")
            }.font(.callout)
        }
    }

    private func optionDetail(_ level: CompressionLevel) -> String {
        switch level {
        case .light: "Gentle compression for detailed images."
        case .balanced: "Recommended for everyday sharing."
        case .strong: "Best for screens. Fine image detail may be lost."
        }
    }
}
