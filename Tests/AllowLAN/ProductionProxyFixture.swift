import Foundation
import Network

/// Only supplies a loopback listener and session ownership. Every byte is
/// parsed and relayed by the shipping LANProxySession, never a test proxy.
final class ProductionProxyFixture: @unchecked Sendable {
    private let queue = DispatchQueue(label: "test.lan.production")
    // All accesses occur on queue, including termination callbacks.
    private var sessions: Set<LANProxySession> = []

    static func run() async {
        let fixture = ProductionProxyFixture()
        let configuredAuth: LANProxyAuthentication? = {
            guard let authIndex = CommandLine.arguments.firstIndex(of: "--auth"),
                  authIndex + 1 < CommandLine.arguments.count else {
                return nil
            }
            let pair = CommandLine.arguments[authIndex + 1]
            guard let colon = pair.firstIndex(of: ":") else { return nil }
            return LANProxyAuthentication(
                username: String(pair[..<colon]),
                password: String(pair[pair.index(after: colon)...])
            )
        }()
        var caCertProvider: (@Sendable () -> Data?)? = nil
        if CommandLine.arguments.contains("--ca-cert-test") {
            caCertProvider = {
                Data("-----BEGIN CERTIFICATE-----\nTEST-AETHERROUTE-ROOT-CA\n-----END CERTIFICATE-----\n".utf8)
            }
        }
        let configuredCACertProvider = caCertProvider
        do {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
            let listener = try NWListener(using: parameters)
            listener.newConnectionHandler = { connection in
                // The client's source port lets the test observe when its own
                // session, not merely its socket, has been reclaimed.
                let clientPort: String
                if case let .hostPort(_, port) = connection.endpoint {
                    clientPort = "\(port.rawValue)"
                } else {
                    clientPort = "unknown"
                }
                let session = LANProxySession(
                    clientConnection: connection, initialMode: .mixed,
                    queue: fixture.queue,
                    // Short enough to observe, long enough to tell apart from
                    // an immediate close.
                    halfCloseTimeout: 2, terminalStateGrace: 1, idleTimeout: 2,
                    authentication: configuredAuth,
                    caCertificateProvider: configuredCACertProvider,
                    onTerminated: { session in
                        fixture.sessions.remove(session)
                        FileHandle.standardOutput.write(Data("closed \(clientPort)\n".utf8))
                    }
                )
                fixture.sessions.insert(session)
                session.start()
            }
            listener.stateUpdateHandler = { state in
                if case .ready = state, let port = listener.port {
                    FileHandle.standardOutput.write(Data("\(port.rawValue)\n".utf8))
                }
                if case .failed = state { exit(1) }
            }
            listener.start(queue: fixture.queue)
            // The parent owns and terminates this isolated child. Bound its
            // lifetime as a fallback if the test runner itself disappears.
            try await Task.sleep(for: .seconds(180))
            listener.cancel()
        } catch { exit(1) }
    }
}
