import Foundation

/// Deliberately accepts no document data, paths, error messages, or user properties.
@MainActor
final class Analytics {
    enum Event: String {
        case firstOpened = "mac_app_first_opened"
        case launched = "mac_app_launched"
        case toolOpened = "mac_tool_opened"
        case prepared = "mac_tool_prepared"
        case saved = "mac_tool_saved"
    }

    static let shared = Analytics(apiKey: bundledKey)
    static let enabledKey = "shareAnonymousUsage"
    private static let installationKey = "analyticsInstallationID"
    private static let firstOpenKey = "analyticsFirstOpenRecorded"

    private static var bundledKey: String {
        #if DEBUG
        return "" // Development, previews, and app-hosted tests never send analytics.
        #else
        return Bundle.main.object(forInfoDictionaryKey: "DipperAnalyticsKey") as? String ?? ""
        #endif
    }

    private let apiKey: String
    private let defaults: UserDefaults
    private let version: String
    private let session: URLSession
    private var tasks: [UUID: URLSessionDataTask] = [:]

    init(apiKey: String, defaults: UserDefaults = .standard,
         version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
         session: URLSession? = nil) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.defaults = defaults
        self.version = version
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 5
        self.session = session ?? URLSession(configuration: configuration)
    }

    var enabled: Bool {
        defaults.object(forKey: Self.enabledKey) == nil || defaults.bool(forKey: Self.enabledKey)
    }

    func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.enabledKey)
        if !enabled {
            tasks.values.forEach { $0.cancel() }
            tasks.removeAll()
            defaults.removeObject(forKey: Self.installationKey)
        }
    }

    func recordLaunch() {
        guard enabled, !apiKey.isEmpty else { return }
        if !defaults.bool(forKey: Self.firstOpenKey) {
            capture(.firstOpened)
            defaults.set(true, forKey: Self.firstOpenKey)
        }
        capture(.launched)
    }

    /// Best effort only: no disk queue, retries, or dependency on network availability.
    func capture(_ event: Event, tool: String? = nil) {
        guard enabled, !apiKey.isEmpty, tasks.count < 20 else { return }
        let installationID: String
        if let existing = defaults.string(forKey: Self.installationKey) {
            installationID = existing
        } else {
            installationID = UUID().uuidString
            defaults.set(installationID, forKey: Self.installationKey)
        }
        var properties: [String: Any] = [
            "distinct_id": installationID,
            "$process_person_profile": false,
            "$geoip_disable": true,
            "$ip": "0.0.0.0",
            "platform": "macos",
            "app_version": version,
        ]
        if let tool { properties["tool"] = tool }
        var request = URLRequest(url: URL(string: "https://us.i.posthog.com/capture/")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("DipperPDF", forHTTPHeaderField: "User-Agent")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "api_key": apiKey, "event": event.rawValue, "properties": properties,
        ])
        let id = UUID()
        let task = session.dataTask(with: request) { [weak self] _, _, _ in
            Task { @MainActor [weak self] in self?.tasks.removeValue(forKey: id) }
        }
        tasks[id] = task
        task.resume()
    }
}
