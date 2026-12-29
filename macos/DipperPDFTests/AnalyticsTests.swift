import Foundation
import XCTest
@testable import DipperPDF

private final class AnalyticsRequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URLRequest] = []
    private var expectation: XCTestExpectation?

    func reset(_ expectation: XCTestExpectation? = nil) {
        lock.lock()
        defer { lock.unlock() }
        requests = []
        self.expectation = expectation
    }

    func record(_ request: URLRequest) {
        lock.lock()
        requests.append(request)
        let expectation = expectation
        lock.unlock()
        expectation?.fulfill()
    }

    func snapshot() -> [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return requests
    }
}

private final class AnalyticsURLProtocol: URLProtocol, @unchecked Sendable {
    static let recorder = AnalyticsRequestRecorder()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        // URLSession can expose POST bodies as streams to custom protocols.
        var captured = request
        if captured.httpBody == nil, let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                guard count > 0 else { break }
                data.append(contentsOf: buffer.prefix(count))
            }
            captured.httpBody = data
        }
        Self.recorder.record(captured)
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}

final class AnalyticsTests: XCTestCase {
    @MainActor func makeClient(key: String = "phc_test", defaults: UserDefaults) -> Analytics {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AnalyticsURLProtocol.self]
        return Analytics(apiKey: key, defaults: defaults, version: "1.2.3",
                         session: URLSession(configuration: configuration))
    }

    @MainActor func testMissingKeyAndOptOutDoNotCreateIdentityOrSendRequests() {
        let name = "AnalyticsTests.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        AnalyticsURLProtocol.recorder.reset()
        let missing = makeClient(key: "  ", defaults: defaults)
        missing.recordLaunch()
        let disabled = makeClient(defaults: defaults)
        disabled.setEnabled(false)
        disabled.recordLaunch()
        disabled.capture(.prepared, tool: "compress")
        XCTAssertTrue(AnalyticsURLProtocol.recorder.snapshot().isEmpty)
        XCTAssertNil(defaults.string(forKey: "analyticsInstallationID"))
        XCTAssertFalse(defaults.bool(forKey: "analyticsFirstOpenRecorded"))
        XCTAssertFalse(makeClient(defaults: defaults).enabled)
    }

    @MainActor func testLaunchEventsUseStableAnonymousIdentityAndPrivacyProperties() async throws {
        let name = "AnalyticsTests.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let sent = expectation(description: "launch events sent")
        sent.expectedFulfillmentCount = 3
        AnalyticsURLProtocol.recorder.reset(sent)
        let client = makeClient(defaults: defaults)
        client.recordLaunch()
        makeClient(defaults: defaults).recordLaunch()
        let sentResult = await XCTWaiter.fulfillment(of: [sent], timeout: 2)
        XCTAssertEqual(sentResult, .completed)
        let requests = AnalyticsURLProtocol.recorder.snapshot()
        XCTAssertEqual(requests.count, 3)
        let bodies = try requests.map { request -> [String: Any] in
            XCTAssertEqual(request.url?.absoluteString, "https://us.i.posthog.com/capture/")
            XCTAssertEqual(request.httpMethod, "POST")
            return try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        }
        XCTAssertEqual(bodies.filter { $0["event"] as? String == "mac_app_first_opened" }.count, 1)
        let properties = try bodies.map { try XCTUnwrap($0["properties"] as? [String: Any]) }
        let ids = try properties.map { try XCTUnwrap($0["distinct_id"] as? String) }
        XCTAssertEqual(Set(ids).count, 1)
        XCTAssertNotNil(UUID(uuidString: try XCTUnwrap(ids.first)))
        for property in properties {
            XCTAssertEqual(Set(property.keys), ["distinct_id", "$process_person_profile", "$geoip_disable", "$ip", "platform", "app_version"])
            XCTAssertEqual(property["$process_person_profile"] as? Bool, false)
            XCTAssertEqual(property["$geoip_disable"] as? Bool, true)
            XCTAssertEqual(property["$ip"] as? String, "0.0.0.0")
            XCTAssertEqual(property["app_version"] as? String, "1.2.3")
        }
    }

    @MainActor func testOptOutClearsIdentityAndReenableGeneratesNewIdentity() async throws {
        let name = "AnalyticsTests.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let sent = expectation(description: "tool event sent")
        AnalyticsURLProtocol.recorder.reset(sent)
        let client = makeClient(defaults: defaults)
        client.capture(.prepared, tool: "compress")
        let sentResult = await XCTWaiter.fulfillment(of: [sent], timeout: 2)
        XCTAssertEqual(sentResult, .completed)
        let previous = try XCTUnwrap(defaults.string(forKey: "analyticsInstallationID"))
        client.setEnabled(false)
        XCTAssertNil(defaults.string(forKey: "analyticsInstallationID"))
        let next = expectation(description: "new anonymous event sent")
        AnalyticsURLProtocol.recorder.reset(next)
        client.setEnabled(true)
        client.capture(.saved, tool: "split")
        let nextResult = await XCTWaiter.fulfillment(of: [next], timeout: 2)
        XCTAssertEqual(nextResult, .completed)
        XCTAssertNotEqual(defaults.string(forKey: "analyticsInstallationID"), previous)
        let request = try XCTUnwrap(AnalyticsURLProtocol.recorder.snapshot().first)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
        XCTAssertEqual(body["event"] as? String, "mac_tool_saved")
        XCTAssertEqual((body["properties"] as? [String: Any])?["tool"] as? String, "split")
    }
}
