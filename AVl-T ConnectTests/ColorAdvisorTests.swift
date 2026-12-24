import XCTest
@testable import AVlTConnect

/// Intercepts URLSession so the tests can inspect exactly what the app would send.
final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?
    nonisolated(unsafe) static var lastRequest: URLRequest?
    nonisolated(unsafe) static var lastBody: Data?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lastRequest = request
        if let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(buffer, maxLength: 4096)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            buffer.deallocate()
            Self.lastBody = data
        } else {
            Self.lastBody = request.httpBody
        }
        let (status, data) = Self.handler?(request) ?? (500, Data())
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class FakeAuth: AuthServicing {
    var currentUID: String? { "u1" }
    var tokenError: Error?
    func signInSilently() async throws -> AuthSession { AuthSession(uid: "u1", isNewUser: false) }
    func idToken() async throws -> String {
        if let tokenError { throw tokenError }
        return "firebase-id-token"
    }
}

@MainActor
final class ColorAdvisorTests: XCTestCase {
    private let request = AdvisorRequest(room: "bedroom", light: .dim, moods: [.calm, .cozy], currentHex: nil, notes: "north facing")
    private let endpoint = URL(string: "https://advisor.example.workers.dev/suggest")!

    private func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: config)
    }

    // MARK: Local advisor

    func testLocalAdvisorGivesFourValidDistinctColors() async throws {
        let result = try await LocalColorAdvisor().suggestions(for: request)
        XCTAssertEqual(result.suggestions.count, 4)
        XCTAssertTrue(result.isOffline)
        XCTAssertEqual(Set(result.suggestions.map(\.hex)).count, 4)
        for suggestion in result.suggestions {
            XCTAssertNotNil(ColorMath.normalizedHex(suggestion.hex))
            XCTAssertFalse(suggestion.reason.isEmpty)
        }
    }

    func testDimRoomsGetLighterColorsThanBrightBoldRooms() throws {
        func meanLuminance(_ r: AdvisorRequest) -> Double {
            let items = LocalColorAdvisor().rank(r)
            return items.compactMap { ColorMath.rgb(fromHex: $0.hex).map(ColorMath.relativeLuminance) }.reduce(0, +) / Double(items.count)
        }
        let dim = meanLuminance(AdvisorRequest(room: "bedroom", light: .dim, moods: [], currentHex: nil, notes: ""))
        let boldBright = meanLuminance(AdvisorRequest(room: "hall", light: .bright, moods: [.bold], currentHex: nil, notes: ""))
        XCTAssertGreaterThan(dim, boldBright)
    }

    // MARK: Remote advisor

    func testRemoteSendsOnlyTheAnswersWithABearerTokenAndNoKey() async throws {
        let reply = ##"{"suggestions":[{"name":"Soft Sage","hex":"#a3b18a","reason":"Calm in dim light."}]}"##
        StubURLProtocol.handler = { _ in (200, Data(reply.utf8)) }
        let advisor = RemoteColorAdvisor(auth: FakeAuth(), endpoint: endpoint, session: session())

        let result = try await advisor.suggestions(for: request)

        XCTAssertEqual(result.suggestions.first?.hex, "#A3B18A")
        XCTAssertFalse(result.isOffline)
        let sent = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(sent.value(forHTTPHeaderField: "Authorization"), "Bearer firebase-id-token")
        XCTAssertNil(sent.url?.query, "no key or data in the URL")
        let body = try XCTUnwrap(StubURLProtocol.lastBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let allowed: Set<String> = ["room", "light", "moods", "currentHex", "notes"]
        XCTAssertTrue(Set(json.keys).isSubset(of: allowed), "only whitelisted fields are sent")
        XCTAssertTrue(Set(["room", "light", "moods", "notes"]).isSubset(of: Set(json.keys)))
        XCTAssertEqual(json["room"] as? String, "bedroom")
        let text = String(decoding: body, as: UTF8.self).lowercased()
        XCTAssertFalse(text.contains("apikey") || text.contains("api_key") || text.contains("aiza") || text.contains("\"key\""))
    }

    func testRemoteDropsReplyEntriesWithBadHex() async throws {
        let reply = ##"{"suggestions":[{"name":"Bad","hex":"red","reason":"x"},{"name":"Good","hex":"#112233","reason":"y"}]}"##
        StubURLProtocol.handler = { _ in (200, Data(reply.utf8)) }
        let result = try await RemoteColorAdvisor(auth: FakeAuth(), endpoint: endpoint, session: session()).suggestions(for: request)
        XCTAssertEqual(result.suggestions.map(\.name), ["Good"])
    }

    func testFallbackUsesBuiltInIdeasWhenTheServerFailsOrRateLimits() async throws {
        for status in [429, 500, 401] {
            StubURLProtocol.handler = { _ in (status, Data()) }
            let advisor = FallbackColorAdvisor(
                primary: RemoteColorAdvisor(auth: FakeAuth(), endpoint: endpoint, session: session()),
                fallback: LocalColorAdvisor()
            )
            let result = try await advisor.suggestions(for: request)
            XCTAssertTrue(result.isOffline, "status \(status)")
            XCTAssertEqual(result.suggestions.count, 4)
        }
    }

    func testNotConfiguredEndpointNeverTouchesTheNetwork() async {
        StubURLProtocol.lastRequest = nil
        let placeholder = AdvisorConfig.endpoint
        let advisor = RemoteColorAdvisor(auth: FakeAuth(), endpoint: placeholder, session: session())
        do {
            _ = try await advisor.suggestions(for: request)
            if !AdvisorConfig.isConfigured { XCTFail("should throw when the Worker URL is a placeholder") }
        } catch {
            XCTAssertNil(StubURLProtocol.lastRequest)
        }
    }

    // MARK: View model

    func testMoodSelectionIsCappedAtThree() {
        let model = ColorAdvisorViewModel(advisor: LocalColorAdvisor())
        for mood in [WallMood.calm, .cozy, .fresh, .bold] { model.toggle(mood) }
        XCTAssertEqual(model.request.moods.count, 3)
        model.toggle(.calm)
        XCTAssertEqual(model.request.moods.count, 2)
    }

    func testNotesAreCapped() {
        let model = ColorAdvisorViewModel(advisor: LocalColorAdvisor())
        model.notes = String(repeating: "a", count: 500)
        XCTAssertEqual(model.notes.count, AdvisorRequest.maxNotesLength)
    }

    // MARK: View model: selection, persistence, offline path

    private final class CountingAdvisor: ColorAdvising {
        let calls: Box
        init(calls: Box) { self.calls = calls }
        final class Box { var count = 0 }
        func suggestions(for request: AdvisorRequest) async throws -> AdvisorResult {
            calls.count += 1
            return AdvisorResult(suggestions: [
                ColorSuggestion(name: "Remote A", hex: "#112233", reason: "r"),
                ColorSuggestion(name: "Remote B", hex: "#445566", reason: "r")
            ], isOffline: false)
        }
    }

    func testAskSelectsFirstSuggestionAndTapChangesIt() async {
        let box = CountingAdvisor.Box()
        let model = ColorAdvisorViewModel(advisor: CountingAdvisor(calls: box))
        await model.ask(online: true)
        XCTAssertEqual(model.selected?.name, "Remote A")
        model.select(model.results!.suggestions[1])
        XCTAssertEqual(model.selected?.name, "Remote B")
    }

    func testResultsSurviveEditingAnswers() async {
        let model = ColorAdvisorViewModel(advisor: CountingAdvisor(calls: .init()))
        await model.ask(online: true)
        model.editAnswers()
        XCTAssertEqual(model.phase, .form)
        XCTAssertNotNil(model.selected)
    }

    func testOfflineAskNeverCallsRemoteAdvisor() async {
        let box = CountingAdvisor.Box()
        let model = ColorAdvisorViewModel(advisor: CountingAdvisor(calls: box))
        await model.ask(online: false)
        XCTAssertEqual(box.count, 0)
        XCTAssertEqual(model.results?.isOffline, true)
        XCTAssertNotNil(model.selected)
    }
}
