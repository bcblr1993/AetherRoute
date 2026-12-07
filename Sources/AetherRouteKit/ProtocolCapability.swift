import Foundation

public struct ProtocolCapability: Identifiable, Equatable, Sendable {
    public enum Readiness: String, Sendable {
        case planned
        case integration
        case verified
    }

    public let id: String
    public let displayName: String
    public let transports: [String]
    public let readiness: Readiness

    public init(
        id: String,
        displayName: String,
        transports: [String],
        readiness: Readiness
    ) {
        self.id = id
        self.displayName = displayName
        self.transports = transports
        self.readiness = readiness
    }
}

public enum ProtocolCatalog {
    public static let releaseTarget: [ProtocolCapability] = [
        .init(id: "http", displayName: "HTTP/HTTPS", transports: ["CONNECT", "TLS", "Basic Auth"], readiness: .integration),
        .init(id: "socks5", displayName: "SOCKS5", transports: ["TCP", "UDP"], readiness: .integration),
        .init(id: "shadowsocks", displayName: "Shadowsocks", transports: ["TCP", "UDP", "ShadowTLS"], readiness: .integration),
        .init(id: "ssr", displayName: "ShadowsocksR", transports: ["TCP", "UDP"], readiness: .integration),
        .init(id: "vmess", displayName: "VMess", transports: ["TCP", "TLS", "WebSocket", "HTTP/2", "gRPC"], readiness: .integration),
        .init(id: "vless", displayName: "VLESS", transports: ["TLS", "REALITY", "WebSocket", "HTTP/2", "gRPC", "XHTTP"], readiness: .integration),
        .init(id: "trojan", displayName: "Trojan", transports: ["TLS", "WebSocket", "gRPC"], readiness: .integration),
        .init(id: "hysteria", displayName: "Hysteria", transports: ["QUIC", "xplus"], readiness: .integration),
        .init(id: "hysteria2", displayName: "Hysteria2", transports: ["QUIC", "Salamander"], readiness: .integration),
        .init(id: "tuic", displayName: "TUIC v5", transports: ["QUIC", "TCP", "UDP Datagram", "UDP Stream"], readiness: .integration),
        .init(id: "snell", displayName: "Snell", transports: ["TCP", "UDP", "Simple OBFS"], readiness: .integration),
        .init(id: "mieru", displayName: "Mieru", transports: ["TCP", "UDP"], readiness: .integration),
        .init(id: "anytls", displayName: "AnyTLS", transports: ["TLS"], readiness: .integration),
        .init(id: "wireguard", displayName: "WireGuard", transports: ["UDP"], readiness: .integration),
        .init(id: "ssh", displayName: "SSH", transports: ["TCP"], readiness: .integration),
        .init(id: "shadowquic", displayName: "ShadowQUIC", transports: ["QUIC"], readiness: .integration),
        .init(id: "naive", displayName: "NaiveProxy", transports: ["HTTPS/2", "TLS"], readiness: .integration),
        .init(id: "juicity", displayName: "Juicity", transports: ["QUIC", "TCP", "UDP"], readiness: .integration),
        .init(id: "masque", displayName: "MASQUE", transports: ["HTTP/3", "QUIC", "UDP"], readiness: .integration)
    ]

}
