import SwiftUI

extension Notification.Name {
    static let requestCloseAllConnections = Notification.Name("com.aetherroute.desktop.requestCloseAllConnections")
}

extension View {
    func confirmClosingConnections(_ request: Binding<Bool>, tunnel: TunnelManager) -> some View {
        modifier(CloseAllConfirmation(request: request, tunnel: tunnel))
    }
}

private struct CloseAllConfirmation: ViewModifier {
    @Binding var request: Bool
    let tunnel: TunnelManager
    @AppStorage("confirmClosingAllConnections") private var confirms = true
    @State private var session: UUID?
    @State private var count = 0
    @State private var confirming = false
    @State private var closing = false
    @State private var message: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: request) { _, requested in
                guard requested else { return }
                request = false
                guard !closing, tunnel.isConnected else { return }
                session = tunnel.providerConnectionID
                count = max(tunnel.telemetry.totalActiveConnections, tunnel.telemetry.connections.count)
                if confirms { confirming = true } else { close() }
            }
            .confirmationDialog(
                AppLocalization.string("Close All Active Connections"),
                isPresented: $confirming,
                titleVisibility: .visible
            ) {
                Button(AppLocalization.string("Close All Connections"), role: .destructive) { close() }
                Button(AppLocalization.string("Cancel"), role: .cancel) {}
            } message: {
                Text(AppLocalization.format("Last sample: %lld connections. Active transfers may be interrupted.", Int64(count)))
            }
            .alert(AppLocalization.string("Connections"), isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )) {
                Button(AppLocalization.string("OK")) { message = nil }
            } message: {
                Text(verbatim: message ?? "")
            }
    }

    private func close() {
        guard !closing else { return }
        closing = true
        let expectedSession = session
        Task { @MainActor in
            defer { closing = false }
            guard tunnel.providerConnectionID == expectedSession,
                  let actual = await tunnel.closeConnectionCount(.all) else {
                message = AppLocalization.string("Could not close the connection. Refresh or try again.")
                return
            }
            message = actual == 0
                ? AppLocalization.string("No connections were closed.")
                : AppLocalization.format("Closed %lld connections.", Int64(actual))
        }
    }
}
