import Foundation

private let cliVersion = "3.5.3"

private enum CLIError: Error, CustomStringConvertible {
    case usage(String)
    case network(String, isUnavailable: Bool)
    case http(status: Int, message: String)
    case decoding(String)
    case urlScheme(String)

    var description: String {
        switch self {
        case let .usage(message):
            message
        case let .network(message, _):
            message
        case let .http(status, message):
            "HTTP \(status): \(message)"
        case let .decoding(message):
            message
        case let .urlScheme(message):
            message
        }
    }

    var exitCode: Int32 {
        switch self {
        case .usage: 2
        default: 1
        }
    }
}

private struct GlobalOptions {
    var host: String
    var port: Int
    var secret: String
    var controlToken: String
    var jsonOutput: Bool
    var useURLScheme: Bool
    var showHelp: Bool
    var showVersion: Bool
}

private enum Command {
    case status
    case proxies
    case select(group: String, node: String)
    case mode(String)
    case latency(group: String, url: String, timeoutMs: Int)
    case connections
    case closeAll
    case connect
    case disconnect
}

private struct VersionPayload: Codable {
    let version: String
    let meta: Bool?
    let premium: Bool?
}

private struct TunPayload: Codable {
    let enable: Bool
    let stack: String?
}

private struct ConfigsPayload: Codable {
    let port: Int?
    let socksPort: Int?
    let redirPort: Int?
    let tproxyPort: Int?
    let mixedPort: Int?
    let allowLan: Bool?
    let bindAddress: String?
    let mode: String
    let logLevel: String?
    let ipv6: Bool?
    let tun: TunPayload?

    private enum CodingKeys: String, CodingKey {
        case port
        case socksPort = "socks-port"
        case redirPort = "redir-port"
        case tproxyPort = "tproxy-port"
        case mixedPort = "mixed-port"
        case allowLan = "allow-lan"
        case bindAddress = "bind-address"
        case mode
        case logLevel = "log-level"
        case ipv6
        case tun
    }
}

private struct StatusJSONPayload: Encodable {
    let version: VersionPayload
    let configs: ConfigsPayload
}

private struct DelayHistoryPayload: Codable {
    let time: String
    let delay: UInt32
}

private struct ProxyInfoPayload: Codable {
    let name: String
    let type: String
    let now: String?
    let all: [String]?
    let history: [DelayHistoryPayload]?
    let udp: Bool?
}

private struct ProxiesEnvelopePayload: Codable {
    let proxies: [String: ProxyInfoPayload]
}

private struct DelayResponsePayload: Codable {
    let delay: UInt32
}

private struct LatencyJSONPayload: Encodable {
    let name: String
    let delay: UInt32
}

private struct ConnectionMetadataPayload: Codable {
    let network: String
    let type: String
    let sourceIP: String
    let destinationIP: String
    let sourcePort: String
    let destinationPort: String
    let host: String
    let dnsMode: String
    let processPath: String
}

private struct ConnectionInfoPayload: Codable {
    let id: String
    let metadata: ConnectionMetadataPayload
    let upload: UInt64
    let download: UInt64
    let start: String
    let chains: [String]
    let rule: String
    let rulePayload: String
}

private struct ConnectionsPayload: Codable {
    let downloadTotal: UInt64
    let uploadTotal: UInt64
    let connections: [ConnectionInfoPayload]
    let memory: UInt64
}

private struct ErrorEnvelope: Decodable {
    let message: String
}

private struct OKActionPayload: Encodable {
    let ok: Bool
    let action: String
    let detail: String?
}

private struct SelectActionPayload: Encodable {
    let ok: Bool
    let group: String
    let node: String
}

private struct ModeActionPayload: Encodable {
    let ok: Bool
    let mode: String
    let transport: String
}

private func printHelp() {
    let text = """
    aetherroute \(cliVersion) — Standalone CLI for AetherRoute External Controller

    USAGE:
      aetherroute [OPTIONS] <COMMAND> [ARGS]

    OPTIONS:
      --host <host>            Controller host (default: AETHERROUTE_CONTROLLER_HOST or 127.0.0.1)
      --port <port>            Controller port (default: AETHERROUTE_CONTROLLER_PORT or 9090)
      --secret <token>         Controller Bearer secret (default: AETHERROUTE_CONTROLLER_SECRET)
      --control-token <token>  URL-scheme control token (default: AETHERROUTE_CONTROL_TOKEN, used only with --url-scheme)
      --json                   Emit machine-readable JSON output
      --url-scheme             Use aetherroute:// URL scheme for supported control actions
      -h, --help               Show this help message
      -v, --version            Show CLI version

    COMMANDS:
      status                               Show controller version, mode, engine, and ports
      proxies                              List proxy groups, current selections, and nodes
      select <group> <node>                Select a proxy node inside a proxy group
      mode <rule|global|direct>            Switch routing mode (supports --url-scheme)
      latency <group> [--url <url>] [--timeout <ms>]
                                           Measure proxy or group latency
      connections                          List active connections and traffic totals
      close-all                            Close all active connections
      connect                              Connect via External Controller (or --url-scheme)
      disconnect                           Disconnect via External Controller (or --url-scheme)
    """
    print(text)
}

private func parseArguments(_ args: [String]) throws -> (GlobalOptions, Command?) {
    let env = ProcessInfo.processInfo.environment
    let defaultHost = env["AETHERROUTE_CONTROLLER_HOST"].flatMap { $0.isEmpty ? nil : $0 } ?? "127.0.0.1"
    let defaultPort: Int
    if let rawEnvPort = env["AETHERROUTE_CONTROLLER_PORT"], !rawEnvPort.isEmpty {
        guard let parsed = Int(rawEnvPort), (1...65535).contains(parsed) else {
            throw CLIError.usage("Invalid AETHERROUTE_CONTROLLER_PORT: \(rawEnvPort)")
        }
        defaultPort = parsed
    } else {
        defaultPort = 9090
    }
    let defaultSecret = env["AETHERROUTE_CONTROLLER_SECRET"] ?? ""
    let defaultControlToken = env["AETHERROUTE_CONTROL_TOKEN"] ?? ""

    var options = GlobalOptions(
        host: defaultHost,
        port: defaultPort,
        secret: defaultSecret,
        controlToken: defaultControlToken,
        jsonOutput: false,
        useURLScheme: false,
        showHelp: false,
        showVersion: false
    )

    var positionals: [String] = []
    var latencyURL = "https://www.gstatic.com/generate_204"
    var latencyTimeoutMs = 5_000

    var index = 1
    while index < args.count {
        let arg = args[index]
        switch arg {
        case "-h", "--help":
            options.showHelp = true
            return (options, nil)
        case "-v", "--version":
            options.showVersion = true
            return (options, nil)
        case "--json":
            options.jsonOutput = true
        case "--url-scheme":
            options.useURLScheme = true
        case "--host":
            index += 1
            guard index < args.count, !args[index].isEmpty else {
                throw CLIError.usage("Missing value for --host")
            }
            options.host = args[index]
        case "--port":
            index += 1
            guard index < args.count, let port = Int(args[index]), (1...65535).contains(port) else {
                throw CLIError.usage("Invalid or missing value for --port (expected 1-65535)")
            }
            options.port = port
        case "--secret":
            index += 1
            guard index < args.count else {
                throw CLIError.usage("Missing value for --secret")
            }
            options.secret = args[index]
        case "--control-token":
            index += 1
            guard index < args.count else {
                throw CLIError.usage("Missing value for --control-token")
            }
            options.controlToken = args[index]
        case "--url":
            index += 1
            guard index < args.count, !args[index].isEmpty else {
                throw CLIError.usage("Missing value for --url")
            }
            latencyURL = args[index]
        case "--timeout":
            index += 1
            guard index < args.count, let ms = Int(args[index]), ms > 0 else {
                throw CLIError.usage("Invalid or missing value for --timeout (expected positive integer ms)")
            }
            latencyTimeoutMs = ms
        default:
            if arg.hasPrefix("-") {
                throw CLIError.usage("Unknown option: \(arg)")
            }
            positionals.append(arg)
        }
        index += 1
    }

    guard let subcommand = positionals.first else {
        throw CLIError.usage("Missing command. Run with --help for usage.")
    }

    let rest = Array(positionals.dropFirst())
    switch subcommand {
    case "status":
        guard rest.isEmpty else {
            throw CLIError.usage("status takes no positional arguments")
        }
        return (options, .status)
    case "proxies":
        guard rest.isEmpty else {
            throw CLIError.usage("proxies takes no positional arguments")
        }
        return (options, .proxies)
    case "select":
        guard rest.count == 2 else {
            throw CLIError.usage("Usage: aetherroute select <group> <node>")
        }
        return (options, .select(group: rest[0], node: rest[1]))
    case "mode":
        guard rest.count == 1 else {
            throw CLIError.usage("Usage: aetherroute mode <rule|global|direct>")
        }
        let normalized = rest[0].lowercased()
        guard ["rule", "global", "direct"].contains(normalized) else {
            throw CLIError.usage("Invalid mode '\(rest[0])'. Expected one of: rule, global, direct.")
        }
        return (options, .mode(normalized))
    case "latency":
        guard rest.count == 1 else {
            throw CLIError.usage("Usage: aetherroute latency <group> [--url <url>] [--timeout <ms>]")
        }
        return (options, .latency(group: rest[0], url: latencyURL, timeoutMs: latencyTimeoutMs))
    case "connections":
        guard rest.isEmpty else {
            throw CLIError.usage("connections takes no positional arguments")
        }
        return (options, .connections)
    case "close-all":
        guard rest.isEmpty else {
            throw CLIError.usage("close-all takes no positional arguments")
        }
        return (options, .closeAll)
    case "connect":
        guard rest.isEmpty else {
            throw CLIError.usage("connect takes no positional arguments")
        }
        return (options, .connect)
    case "disconnect":
        guard rest.isEmpty else {
            throw CLIError.usage("disconnect takes no positional arguments")
        }
        return (options, .disconnect)
    default:
        throw CLIError.usage("Unknown command '\(subcommand)'. Run with --help for usage.")
    }
}

private struct ControllerClient {
    let options: GlobalOptions
    let session: URLSession

    init(options: GlobalOptions) {
        self.options = options
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 30
        self.session = URLSession(configuration: config)
    }

    private func encodePathSegment(_ segment: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        return segment.addingPercentEncoding(withAllowedCharacters: allowed) ?? segment
    }

    private func buildURL(pathSegments: [String], queryItems: [URLQueryItem] = []) throws -> URL {
        var components = URLComponents()
        components.scheme = "http"
        components.host = options.host
        components.port = options.port
        components.percentEncodedPath = "/" + pathSegments.map(encodePathSegment).joined(separator: "/")
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw CLIError.usage("Invalid controller URL for host '\(options.host)' and port \(options.port)")
        }
        return url
    }

    func request(
        method: String,
        pathSegments: [String],
        queryItems: [URLQueryItem] = [],
        body: Data? = nil
    ) async throws -> Data {
        let url = try buildURL(pathSegments: pathSegments, queryItems: queryItems)
        var req = URLRequest(url: url)
        req.httpMethod = method
        if !options.secret.isEmpty {
            req.setValue("Bearer \(options.secret)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            req.httpBody = body
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch let urlError as URLError {
            let unavailable = urlError.code == .cannotConnectToHost
                || urlError.code == .cannotFindHost
                || urlError.code == .networkConnectionLost
                || urlError.code == .timedOut
            throw CLIError.network(
                "Failed to connect to controller at \(options.host):\(options.port): \(urlError.localizedDescription)",
                isUnavailable: unavailable
            )
        } catch {
            throw CLIError.network(
                "Request failed: \(error.localizedDescription)",
                isUnavailable: false
            )
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw CLIError.network("Unexpected non-HTTP response from controller", isUnavailable: false)
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let decodedMessage = (try? JSONDecoder().decode(ErrorEnvelope.self, from: data))?.message
            let fallbackText = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let message: String
            if let decodedMessage, !decodedMessage.isEmpty {
                message = decodedMessage
            } else if let fallbackText, !fallbackText.isEmpty {
                message = fallbackText
            } else if httpResponse.statusCode == 401 {
                message = "Unauthorized (check --secret or AETHERROUTE_CONTROLLER_SECRET)"
            } else {
                message = HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode)
            }
            throw CLIError.http(status: httpResponse.statusCode, message: message)
        }

        return data
    }
}

private func openControlURLScheme(
    action: String,
    queryItems: [URLQueryItem] = [],
    controlToken: String
) throws -> String {
    var components = URLComponents()
    components.scheme = "aetherroute"
    components.host = action
    var items = queryItems
    if !controlToken.isEmpty {
        items.append(URLQueryItem(name: "token", value: controlToken))
    }
    if !items.isEmpty {
        components.queryItems = items
    }
    guard let url = components.url else {
        throw CLIError.urlScheme("Failed to construct control URL for action '\(action)'")
    }

    var redactedComponents = URLComponents()
    redactedComponents.scheme = "aetherroute"
    redactedComponents.host = action
    var redactedItems = queryItems
    if !controlToken.isEmpty {
        redactedItems.append(URLQueryItem(name: "token", value: "<redacted>"))
    }
    if !redactedItems.isEmpty {
        redactedComponents.queryItems = redactedItems
    }
    let redactedDisplay = redactedComponents.url?.absoluteString ?? "aetherroute://\(action)"

    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    process.arguments = ["-g", url.absoluteString]
    let stderrPipe = Pipe()
    process.standardError = stderrPipe
    do {
        try process.run()
        process.waitUntilExit()
    } catch {
        throw CLIError.urlScheme("Failed to invoke /usr/bin/open for \(redactedDisplay): \(error.localizedDescription)")
    }
    guard process.terminationStatus == 0 else {
        let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        let errText = String(data: errData, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let sanitizedErr = controlToken.isEmpty ? errText : errText.replacingOccurrences(of: controlToken, with: "<redacted>")
        throw CLIError.urlScheme(
            sanitizedErr.isEmpty
                ? "Failed to open \(redactedDisplay) (exit \(process.terminationStatus))"
                : sanitizedErr
        )
    }
    return redactedDisplay
}

private func printJSON<T: Encodable>(_ value: T) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(value)
    guard let text = String(data: data, encoding: .utf8) else {
        throw CLIError.decoding("Failed to encode JSON output as UTF-8")
    }
    print(text)
}

private func printPrettyJSONData(_ data: Data) throws {
    let object = try JSONSerialization.jsonObject(with: data)
    let formatted = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    guard let text = String(data: formatted, encoding: .utf8) else {
        throw CLIError.decoding("Failed to decode JSON response")
    }
    print(text)
}

private func formatByteCount(_ bytes: UInt64) -> String {
    let units = ["B", "KB", "MB", "GB", "TB"]
    var value = Double(bytes)
    var unitIndex = 0
    while value >= 1024.0 && unitIndex < units.count - 1 {
        value /= 1024.0
        unitIndex += 1
    }
    if unitIndex == 0 {
        return "\(bytes) B"
    }
    return String(format: "%.2f %@", value, units[unitIndex])
}

private func executeCommand(_ command: Command, options: GlobalOptions) async throws {
    let client = ControllerClient(options: options)

    switch command {
    case .status:
        async let versionData = client.request(method: "GET", pathSegments: ["version"])
        async let configsData = client.request(method: "GET", pathSegments: ["configs"])
        let (vData, cData) = try await (versionData, configsData)
        let decoder = JSONDecoder()
        let version = try decoder.decode(VersionPayload.self, from: vData)
        let configs = try decoder.decode(ConfigsPayload.self, from: cData)
        if options.jsonOutput {
            try printJSON(StatusJSONPayload(version: version, configs: configs))
        } else {
            let engineLabel = (configs.tun?.enable ?? false) ? "TUN" : "Transparent/Proxy"
            print("Version:    \(version.version)")
            print("Mode:       \(configs.mode)")
            print("Engine:     \(engineLabel)")
            print("HTTP Port:  \(configs.port ?? 0)")
            print("SOCKS Port: \(configs.socksPort ?? 0)")
            print("Allow LAN:  \((configs.allowLan ?? false) ? "yes" : "no")")
            if let logLevel = configs.logLevel {
                print("Log Level:  \(logLevel)")
            }
        }

    case .proxies:
        let data = try await client.request(method: "GET", pathSegments: ["proxies"])
        if options.jsonOutput {
            try printPrettyJSONData(data)
        } else {
            let envelope = try JSONDecoder().decode(ProxiesEnvelopePayload.self, from: data)
            let groups = envelope.proxies.values
                .filter { !($0.all ?? []).isEmpty }
                .sorted { $0.name < $1.name }
            if groups.isEmpty {
                print("No proxy groups available.")
                return
            }
            for group in groups {
                let current = group.now ?? "-"
                let delayText = group.history?.last.map { " (\($0.delay) ms)" } ?? ""
                print("[\(group.name)] (\(group.type)) -> \(current)\(delayText)")
                for member in group.all ?? [] {
                    let marker = (member == group.now) ? "*" : " "
                    let memberDelay = envelope.proxies[member]?.history?.last.map { " [\($0.delay) ms]" } ?? ""
                    print("  \(marker) \(member)\(memberDelay)")
                }
            }
        }

    case let .select(group, node):
        struct SelectBody: Encodable { let name: String }
        let body = try JSONEncoder().encode(SelectBody(name: node))
        _ = try await client.request(method: "PUT", pathSegments: ["proxies", group], body: body)
        if options.jsonOutput {
            try printJSON(SelectActionPayload(ok: true, group: group, node: node))
        } else {
            print("Selected '\(node)' in '\(group)'.")
        }

    case let .mode(targetMode):
        if options.useURLScheme {
            let opened = try openControlURLScheme(
                action: "set-mode",
                queryItems: [URLQueryItem(name: "mode", value: targetMode)],
                controlToken: options.controlToken
            )
            if options.jsonOutput {
                try printJSON(ModeActionPayload(ok: true, mode: targetMode, transport: opened))
            } else {
                print("Requested routing mode '\(targetMode)' via \(opened).")
            }
            return
        }

        struct ModePatchBody: Encodable { let mode: String }
        let body = try JSONEncoder().encode(ModePatchBody(mode: targetMode))
        _ = try await client.request(method: "PATCH", pathSegments: ["configs"], body: body)
        if options.jsonOutput {
            try printJSON(ModeActionPayload(ok: true, mode: targetMode, transport: "controller"))
        } else {
            print("Routing mode set to '\(targetMode)'.")
        }

    case let .latency(group, url, timeoutMs):
        let query = [
            URLQueryItem(name: "url", value: url),
            URLQueryItem(name: "timeout", value: String(timeoutMs)),
        ]
        let data = try await client.request(
            method: "GET",
            pathSegments: ["proxies", group, "delay"],
            queryItems: query
        )
        let payload = try JSONDecoder().decode(DelayResponsePayload.self, from: data)
        if options.jsonOutput {
            try printJSON(LatencyJSONPayload(name: group, delay: payload.delay))
        } else {
            print("\(group): \(payload.delay) ms")
        }

    case .connections:
        let data = try await client.request(method: "GET", pathSegments: ["connections"])
        if options.jsonOutput {
            try printPrettyJSONData(data)
        } else {
            let payload = try JSONDecoder().decode(ConnectionsPayload.self, from: data)
            print("Active connections: \(payload.connections.count)")
            print("Upload total:       \(formatByteCount(payload.uploadTotal))")
            print("Download total:     \(formatByteCount(payload.downloadTotal))")
            print("Memory:             \(formatByteCount(payload.memory))")
            for conn in payload.connections {
                let host = conn.metadata.host.isEmpty ? conn.metadata.destinationIP : conn.metadata.host
                let chain = conn.chains.joined(separator: " -> ")
                print("  [\(conn.metadata.type)] \(host):\(conn.metadata.destinationPort) via \(chain) (\(conn.rule))")
            }
        }

    case .closeAll:
        _ = try await client.request(method: "DELETE", pathSegments: ["connections"])
        if options.jsonOutput {
            try printJSON(OKActionPayload(ok: true, action: "close-all", detail: nil))
        } else {
            print("Closed all active connections.")
        }

    case .connect:
        if options.useURLScheme {
            let opened = try openControlURLScheme(action: "connect", controlToken: options.controlToken)
            if options.jsonOutput {
                try printJSON(OKActionPayload(ok: true, action: "connect", detail: opened))
            } else {
                print("Sent connect request via \(opened).")
            }
            return
        }
        _ = try await client.request(method: "POST", pathSegments: ["aether", "connect"])
        if options.jsonOutput {
            try printJSON(OKActionPayload(ok: true, action: "connect", detail: "controller"))
        } else {
            print("Sent connect request via controller.")
        }

    case .disconnect:
        if options.useURLScheme {
            let opened = try openControlURLScheme(action: "disconnect", controlToken: options.controlToken)
            if options.jsonOutput {
                try printJSON(OKActionPayload(ok: true, action: "disconnect", detail: opened))
            } else {
                print("Sent disconnect request via \(opened).")
            }
            return
        }
        _ = try await client.request(method: "POST", pathSegments: ["aether", "disconnect"])
        if options.jsonOutput {
            try printJSON(OKActionPayload(ok: true, action: "disconnect", detail: "controller"))
        } else {
            print("Sent disconnect request via controller.")
        }
    }
}

private func writeError(_ message: String) {
    FileHandle.standardError.write(Data("Error: \(message)\n".utf8))
}

do {
    let (options, maybeCommand) = try parseArguments(CommandLine.arguments)
    if options.showHelp {
        printHelp()
        exit(0)
    }
    if options.showVersion {
        print("aetherroute \(cliVersion)")
        exit(0)
    }
    guard let command = maybeCommand else {
        exit(2)
    }
    try await executeCommand(command, options: options)
} catch let error as CLIError {
    writeError(error.description)
    exit(error.exitCode)
} catch {
    writeError(error.localizedDescription)
    exit(1)
}
