#if os(iOS)
import StrandPush
import XCTest
@testable import NOOP_Staging

@MainActor
final class DoubleTapWebRequestTests: XCTestCase {
    private final class MemoryVault: SecretVault {
        var items: [String: Data] = [:]
        func read(service: String, account: String) -> Data? { items[service + account] }
        func write(_ data: Data, service: String, account: String) -> Bool {
            items[service + account] = data
            return true
        }
        func delete(service: String, account: String) { items[service + account] = nil }
    }

    private actor Receiver: PushHTTP {
        private(set) var posts: [(url: String, body: Data)] = []
        let outcome: PushDeliveryOutcome
        init(_ outcome: PushDeliveryOutcome) { self.outcome = outcome }
        func get(_ url: String, headers: [String: String]) async -> PushDeliveryOutcome { outcome }
        func post(_ url: String, headers: [String: String], body: Data) async -> PushDeliveryOutcome {
            posts.append((url, body))
            return outcome
        }
    }

    override func setUp() async throws { secretVaultOverride = MemoryVault() }
    override func tearDown() async throws { secretVaultOverride = nil }

    func testCallsTheSavedAddressOnceWithNothingAboutTheWearer() async {
        let receiver = Receiver(.response(status: 200, body: Data()))
        let request = DoubleTapWebRequest(http: receiver)
        XCTAssertNil(request.save("http://192.168.0.10:8123/api/webhook/abc"))
        let outcome = await request.send()
        XCTAssertEqual(outcome, .answered(status: 200))
        XCTAssertEqual(request.lastOutcome, .answered(status: 200))
        let posts = await receiver.posts
        XCTAssertEqual(posts.map(\.url), ["http://192.168.0.10:8123/api/webhook/abc"])
        XCTAssertEqual(posts.map(\.body), [Data("{}".utf8)])
    }

    func testNoAddressMeansNoRequest() async {
        let receiver = Receiver(.response(status: 200, body: Data()))
        let outcome = await DoubleTapWebRequest(http: receiver).send()
        XCTAssertNil(outcome)
        let posts = await receiver.posts
        XCTAssertTrue(posts.isEmpty)
    }

    func testARefusedOrClearedAddressForgetsTheOldOne() {
        let request = DoubleTapWebRequest(http: Receiver(.response(status: 200, body: Data())))
        request.save("https://home.example/api/webhook/abc")
        XCTAssertEqual(request.address, "https://home.example/api/webhook/abc")
        XCTAssertEqual(request.save("http://home.example/api/webhook/abc"), .httpRequiresLocalAddress)
        XCTAssertEqual(request.address, "")
        request.save("https://home.example/api/webhook/abc")
        XCTAssertNil(request.save("  "))
        XCTAssertEqual(request.address, "")
    }

    func testAFailureIsKeptAndItsLogTextHasNoAddress() async {
        let request = DoubleTapWebRequest(http: Receiver(.failed(PushFailure(.networkTimeout))))
        request.save("https://home.example/api/webhook/secret")
        let outcome = await request.send()
        XCTAssertEqual(outcome, .failed(PushFailure(.networkTimeout)))
        XCTAssertEqual(outcome?.logText.contains("secret"), false)
    }
}
#endif
