import AppKit
import UniformTypeIdentifiers

@MainActor
enum FilePanels {
    static let exportFolderKey = "exportFolderBookmark"
    static let showInFinderKey = "showInFinderAfterSaving"

    static func bookmark(for url: URL) throws -> Data {
        try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    static func resolveFolder(_ data: Data, stale: inout Bool) -> URL? {
        return try? URL(resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI, .withoutMounting],
                        relativeTo: nil, bookmarkDataIsStale: &stale)
    }

    private static func runExportPanel(_ panel: NSSavePanel) -> URL? {
        let data = UserDefaults.standard.data(forKey: exportFolderKey)
        var stale = false
        let folder = data.flatMap { resolveFolder($0, stale: &stale) }
        let accessed = folder?.startAccessingSecurityScopedResource() ?? false
        defer {
            if accessed { folder?.stopAccessingSecurityScopedResource() }
        }
        if let folder, (try? folder.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
            if stale, let refreshed = try? bookmark(for: folder) {
                UserDefaults.standard.set(refreshed, forKey: exportFolderKey)
            }
            panel.directoryURL = folder
        }
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func open(multiple: Bool) -> [URL] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = multiple
        panel.canChooseDirectories = false
        panel.prompt = "Add PDF"
        return panel.runModal() == .OK ? panel.urls : []
    }
    static func folder(title: String = "Choose a folder for split PDFs", prompt: String = "Save Here") -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.title = title
        panel.prompt = prompt
        return runExportPanel(panel)
    }
    static func save(name: String, contentType: UTType = .pdf) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [contentType]
        panel.nameFieldStringValue = name
        panel.canCreateDirectories = true
        panel.title = contentType == .plainText ? "Save extracted text" : "Save a new PDF"
        return runExportPanel(panel)
    }
}
