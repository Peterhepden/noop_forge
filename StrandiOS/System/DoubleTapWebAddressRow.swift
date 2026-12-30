#if os(iOS)
import StrandDesign
import StrandPush
import SwiftUI

/// The address field under "Call a web address", what is wrong with it, and how the last call ended.
struct DoubleTapWebAddressRow: View {
    @ObservedObject private var request = DoubleTapWebRequest.shared
    @State private var address = DoubleTapWebRequest.shared.address
    @State private var problem: PushEndpointPolicy.Problem?

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            TextField(text: $address, prompt: Text(verbatim: "https://")) { Text("Call a web address") }
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .font(StrandFont.mono(13))
                .onChange(of: address) { _, typed in problem = request.save(typed) }
            if let status {
                Text(verbatim: status).settingsCaption()
            }
            Text("Sends an empty request to this address, also while Forge is in the background. The address is kept in the iPhone's keychain.")
                .settingsCaption()
        }
    }

    private var status: String? {
        switch problem {
        case .userInfoNotAllowed: return SelfHostedPushSettingsView.problemText(.malformedURL)
        case .some(let problem): return SelfHostedPushSettingsView.problemText(problem)
        case nil: break
        }
        switch request.lastOutcome {
        case .answered(let status): return String(localized: "The address answered: HTTP \(status)")
        case .failed(let failure): return SelfHostedPushSettingsView.failureText(failure.safeCode)
        case nil: return nil
        }
    }
}
#endif
