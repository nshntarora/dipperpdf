import Foundation
import SwiftUI

enum IndiaNightEasterEgg {
    static func isEligible(regionCode: String?, date: Date, calendar: Calendar) -> Bool {
        guard regionCode?.uppercased() == "IN" else { return false }
        let hour = calendar.component(.hour, from: date)
        return hour >= 20 || hour < 6
    }

    static func isEligibleNow(at date: Date = .now) -> Bool {
        isEligible(
            regionCode: Locale.autoupdatingCurrent.region?.identifier,
            date: date,
            calendar: .autoupdatingCurrent
        )
    }
}

private struct IndiaNightEasterEggMessage: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            if IndiaNightEasterEgg.isEligibleNow(at: context.date) {
                Text("You're using Dipper at night, noice!")
                    .font(DipperTheme.captionFont)
                    .foregroundStyle(DipperTheme.secondary)
                    .accessibilityLabel("You're using Dipper at night, noice!")
            }
        }
    }
}

@MainActor
final class WorkspaceSession: ObservableObject {
    @Published var tool: PDFTool?
    @Published var files: [URL] = []
    @Published var generation = UUID()
    weak var active: ToolModel?
    private var pending: (PDFResult, [URL])?

    func open(_ next: PDFTool?, urls: [URL] = [], output: PDFResult? = nil) {
        guard active?.busy != true else { return }
        if output == nil && active?.confirmDiscard() == false { return }
        pending = output.map { ($0, active?.files.flatMap(\.sources) ?? []) }
        active = nil
        files = urls
        tool = next
        generation = UUID()
    }

    func attach(_ model: ToolModel, to destination: PDFTool) {
        guard tool == destination else { return }
        active = model
        if let pending {
            self.pending = nil
            model.continueWith(pending.0, sources: pending.1)
        } else if !files.isEmpty {
            let urls = files
            files = []
            model.add(urls, multiple: destination == .merge || destination == .compare)
        }
    }
}

struct AppShell: View {
    @StateObject private var session: WorkspaceSession
    @State private var encrypted = false
    @State private var query = ""
    @State private var columns = NavigationSplitViewVisibility.all
    @FocusState private var searching: Bool
    @AppStorage("favoriteTools") private var favorites = ""
    private let toolDestination: (PDFTool) -> AnyView
    private let sidebarControlActiveState: ControlActiveState

    init(initialSelection: String? = "home",
         toolDestination: @escaping (PDFTool) -> AnyView = { AnyView($0.destination) },
         sidebarControlActiveState: ControlActiveState = .active) {
        let session = WorkspaceSession()
        session.tool = initialSelection.flatMap(PDFTool.init(rawValue:))
        _session = StateObject(wrappedValue: session)
        self.toolDestination = toolDestination
        self.sidebarControlActiveState = sidebarControlActiveState
    }

    private var pinned: [PDFTool] { favorites.split(separator: ",").compactMap { PDFTool(rawValue: String($0)) } }
    private var matches: [PDFTool] { PDFTool.allCases.filter { $0.matches(query) && $0.accepts(session.files.count) } }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            VStack(spacing: 8) {
                HStack {
                    DipperAppIcon(size: 42)
                    Text("DipperPDF").font(DipperTheme.headingFont)
                    Spacer(minLength: 0)
                }.padding(.horizontal, 16).padding(.top, 8)
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(DipperTheme.accent)
                    TextField("Search tools", text: $query).textFieldStyle(.plain).focused($searching)
                        .onSubmit { if let first = matches.first { choose(first) } }
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }.padding(7).background(DipperTheme.surface, in: RoundedRectangle(cornerRadius: 8)).padding(.horizontal, 12)
                List(selection: Binding<String?>(get: { session.tool?.id ?? "home" }, set: { id in
                    guard let id, id != (session.tool?.id ?? "home") else { return }
                    if let tool = PDFTool(rawValue: id) { choose(tool) }
                    else { session.open(nil) }
                })) {
                    sidebarLabel("Home", icon: Image(systemName: "house"), selected: session.tool == nil).tag("home")
                    if query.isEmpty {
                        if !pinned.isEmpty { group("Favorites", pinned) }
                        ForEach(PDFTool.homeGroups, id: \.title) { section in
                            group(section.title, section.tools.filter { !pinned.contains($0) })
                        }
                    } else {
                        group("Search Results", matches)
                        if matches.isEmpty { Text("No matching tools").foregroundStyle(DipperTheme.secondary) }
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .environment(\.controlActiveState, sidebarControlActiveState)
                .environment(\.defaultMinListRowHeight, 27)
                SettingsLink {
                    Label {
                        Text("Settings")
                    } icon: {
                        Image(systemName: "gearshape").foregroundStyle(DipperTheme.accent)
                    }
                }
                .buttonStyle(.plain).frame(maxWidth: .infinity, alignment: .leading).padding(16)
            }
            .foregroundStyle(DipperTheme.ink)
            .background(DipperTheme.sidebar)
            .navigationSplitViewColumnWidth(min: 205, ideal: 224, max: 280)
        } detail: {
            GeometryReader { geo in
                Group {
                    if let tool = session.tool {
                        toolDestination(tool).id(session.generation)
                    } else { home }
                }.frame(width: geo.size.width, height: geo.size.height)
            }
            .foregroundStyle(DipperTheme.ink)
            .background(DipperTheme.background)
            .navigationTitle(session.tool?.title ?? "DipperPDF")
            .toolbarBackground(DipperTheme.background, for: .windowToolbar)
            .toolbarBackground(.visible, for: .windowToolbar)
            .toolbar {
                Button {
                    columns = .all
                    Task { @MainActor in await Task.yield(); searching = true }
                } label: { Label("Find a tool", systemImage: "magnifyingglass") }
                .keyboardShortcut("k").help("Find a tool (⌘K)")
            }
        }
        .environment(\.workspaceSession, session)
        .task(id: session.files) {
            encrypted = false
            guard session.tool == nil, session.files.count == 1, let url = session.files.first else { return }
            if (try? await PDFEngine.shared.loadForUnlock(url)) != nil, !Task.isCancelled { encrypted = true }
        }
        .onOpenURL { url in
            if url.isFileURL { session.open(nil, urls: session.tool == nil ? session.files + [url] : [url]) }
        }
    }

    private func sidebarLabel(_ title: String, icon: Image, selected: Bool) -> some View {
        Label {
            Text(title).foregroundStyle(selected ? DipperTheme.background : DipperTheme.ink)
        } icon: {
            icon.foregroundStyle(selected ? DipperTheme.background : DipperTheme.accent)
        }
        .listRowBackground(selected ? DipperTheme.accent : Color.clear)
    }

    private func choose(_ tool: PDFTool) {
        guard tool.accepts(session.files.count) else { return }
        query = ""
        searching = false
        session.open(tool, urls: session.files)
    }

    @ViewBuilder private func group(_ title: String, _ tools: [PDFTool]) -> some View {
        if !tools.isEmpty {
            Section(title) {
                ForEach(tools) { tool in
                    sidebarLabel(tool.title, icon: tool.icon, selected: session.tool == tool)
                        .tag(tool.id).help(tool.subtitle)
                        .disabled(!tool.accepts(session.files.count))
                        .contextMenu {
                            Button(pinned.contains(tool) ? "Remove from Favorites" : "Add to Favorites") {
                                let next = pinned.contains(tool) ? pinned.filter { $0 != tool } : pinned + [tool]
                                favorites = next.map(\.id).joined(separator: ",")
                            }
                        }
                        .dropDestination(for: URL.self) { urls, _ in
                            guard !urls.isEmpty, urls.allSatisfy(\.isFileURL), tool.accepts(urls.count) else { return false }
                            session.open(tool, urls: urls)
                            return true
                        }
                }
            }
        }
    }

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 16) {
                    DipperAppIcon(size: 76)
                    Text("What would you like to do?").font(DipperTheme.displayFont)
                }
                if session.files.isEmpty {
                    FileDropZone(multiple: true) { if !$0.isEmpty { session.files = $0 } }
                } else {
                    HStack {
                        Label(session.files.count == 1 ? session.files[0].lastPathComponent : "\(session.files.count) PDFs selected", systemImage: "doc.richtext")
                            .lineLimit(1).font(DipperTheme.headingFont)
                        Spacer()
                        Button("Change…") {
                            let files = FilePanels.open(multiple: true)
                            if !files.isEmpty { session.files = files }
                        }.keyboardShortcut("o")
                        Button("Clear") { session.files = [] }
                    }.padding().toolSurface()
                }
                let primary = encrypted ? [PDFTool.unlock] : session.files.count > 1 ? PDFTool.allCases.filter { $0.accepts(session.files.count) } : PDFTool.common
                Text(encrypted ? "This PDF is encrypted. Unlock it first." : session.files.isEmpty ? "Common tasks" : "Choose a tool").font(DipperTheme.headingFont)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(primary) { tool in
                        Button { choose(tool) } label: {
                            VStack(spacing: 10) {
                                ToolIllustration(tool: tool, compact: true)
                                Text(tool.title).font(.headline)
                            }.frame(maxWidth: .infinity).padding(.vertical, 12).toolSurface().contentShape(Rectangle())
                        }.buttonStyle(.plain).help(tool.subtitle).accessibilityHint(tool.subtitle)
                    }
                }
                if session.files.count <= 1 && !encrypted {
                    Text("More tools").font(DipperTheme.headingFont)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                        ForEach(PDFTool.allCases.filter { !primary.contains($0) }) { tool in
                            Button { choose(tool) } label: {
                                HStack(spacing: 12) {
                                    tool.icon.frame(width: 22).foregroundStyle(DipperTheme.accent)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(tool.title).font(.headline)
                                        Text(tool.subtitle).font(.callout).foregroundStyle(DipperTheme.secondary)
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                IndiaNightEasterEggMessage()
            }.padding(28).frame(maxWidth: 940).frame(maxWidth: .infinity)
        }
    }
}

extension EnvironmentValues {
    @Entry var workspaceSession: WorkspaceSession? = nil
}
