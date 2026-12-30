#if os(iOS)
import Foundation
import StrandPush

/// The strap double-tap's "Call a web address": one empty POST to an address the wearer typed, such as a Home
/// Assistant webhook. "Run a Shortcut…" opens a `shortcuts://` URL, which iOS refuses unless NOOP is on screen;
/// a request also goes out when the strap wakes NOOP in the background or on a locked phone.
///
/// The address follows the self-hosted push's rule (`PushEndpointPolicy`: HTTPS anywhere, plain HTTP only inside
/// the wearer's own network or tailnet). A webhook address is a password in itself, so it lives in the Keychain
/// and never in UserDefaults, a backup or the log.
@MainActor
final class DoubleTapWebRequest: ObservableObject {
    static let shared = DoubleTapWebRequest()

    enum Outcome: Equatable {
        case answered(status: Int)
        case failed(PushFailure)

        /// For the strap log: a status or a safe category, never the address.
        var logText: String {
            switch self {
            case .answered(let status): return "HTTP \(status)"
            case .failed(let failure): return failure.safeCode
            }
        }
    }

    /// How the last call ended, for the settings row; nil before the first and after the address changed.
    @Published private(set) var lastOutcome: Outcome?

    private static let service = "com.noop.doubletap"
    private static let account = "web-address"
    private let http: any PushHTTP

    init(http: any PushHTTP = URLSessionPushHTTP(wifiOnly: false)) {
        self.http = http
    }

    var address: String {
        secretVault().read(service: Self.service, account: Self.account)
            .flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// Keeps the address when the rule accepts it and forgets the old one when it does not, so a tap never calls an
    /// address the field no longer shows. Returns what is wrong with it; blank is no problem, only no address.
    @discardableResult
    func save(_ raw: String) -> PushEndpointPolicy.Problem? {
        lastOutcome = nil
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            secretVault().delete(service: Self.service, account: Self.account)
            return nil
        }
        switch PushEndpointPolicy.validate(raw) {
        case .valid(let endpoint):
            _ = secretVault().write(Data(endpoint.url.utf8), service: Self.service, account: Self.account)
            return nil
        case .invalid(let problem):
            secretVault().delete(service: Self.service, account: Self.account)
            return problem
        }
    }

    /// Calls the saved address once; nil when there is none. Holds background time meanwhile, because a tap may
    /// have woken the app only for the Bluetooth event.
    @discardableResult
    func send() async -> Outcome? {
        guard let url = PushEndpointPolicy.validate(address).endpoint?.url else { return nil }
        let time = AppLeaveTime("double-tap web address")
        defer { time.end() }
        let outcome: Outcome
        switch await http.post(url, headers: ["Content-Type": "application/json"], body: Data("{}".utf8)) {
        case .response(let status, _): outcome = .answered(status: status)
        case .failed(let failure): outcome = .failed(failure)
        }
        lastOutcome = outcome
        return outcome
    }
}
#endif
