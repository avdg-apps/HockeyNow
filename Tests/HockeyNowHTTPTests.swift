import XCTest
@testable import hockeynow

/// Answers requests to hockeynow.test from a closure so no network is needed.
nonisolated final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "hockeynow.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            guard let handler = StubURLProtocol.handler else { throw URLError(.badServerResponse) }
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    override func stopLoading() {}
}

@MainActor
final class HockeyNowHTTPTests: XCTestCase {
    private let url = URL(string: "https://hockeynow.test/scoreboard")!

    override func setUp() {
        URLProtocol.registerClass(StubURLProtocol.self)
        HockeyNowHTTP.clear()
    }

    override func tearDown() {
        URLProtocol.unregisterClass(StubURLProtocol.self)
        StubURLProtocol.handler = nil
        HockeyNowHTTP.clear()
    }

    private func respond(_ status: Int, _ body: String) {
        StubURLProtocol.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
        }
    }

    func testOnlineResponsePassesThrough() async throws {
        respond(200, "fresh")
        let (data, response) = try await HockeyNowHTTP.data(from: url)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "fresh")
        XCTAssertNil((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-HockeyNow-Cache"))
    }

    func testOfflineFallsBackToTheLastGoodCopy() async throws {
        respond(200, "saved")
        _ = try await HockeyNowHTTP.data(from: url)
        StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let (data, response) = try await HockeyNowHTTP.data(from: url)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "saved")
        XCTAssertEqual((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-HockeyNow-Cache"), "stale")
    }

    func testServerErrorFallsBackButClientErrorDoesNot() async throws {
        respond(200, "saved")
        _ = try await HockeyNowHTTP.data(from: url)
        respond(503, "oops")
        XCTAssertEqual(String(decoding: try await HockeyNowHTTP.data(from: url).0, as: UTF8.self), "saved")
        respond(404, "missing")
        XCTAssertEqual(String(decoding: try await HockeyNowHTTP.data(from: url).0, as: UTF8.self), "missing")
    }

    func testOfflineWithNothingCachedStillThrows() async {
        StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        do { _ = try await HockeyNowHTTP.data(from: url); XCTFail("expected an error") }
        catch { XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet) }
    }

    func testServingFromCachePostsANotification() async throws {
        respond(200, "saved")
        _ = try await HockeyNowHTTP.data(from: url)
        let posted = expectation(forNotification: HockeyNowHTTP.servedCachedData, object: nil)
        StubURLProtocol.handler = { _ in throw URLError(.timedOut) }
        _ = try await HockeyNowHTTP.data(from: url)
        await fulfillment(of: [posted], timeout: 1)
    }
}
