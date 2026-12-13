import CoreFoundation
import Darwin
import Foundation

public struct ProfileConfigurationSummary: Equatable, Sendable {
    public let dns: DNSConfigurationSummary
    public let proxies: [ProxyConfigurationSummary]
    public let proxyGroups: [ProxyGroupConfigurationSummary]
    public let proxyProviders: [ProviderConfigurationSummary]
    public let rules: [RuleConfigurationSummary]
    public let allRules: [RuleConfigurationSummary]
    public let ruleProviders: [ProviderConfigurationSummary]
    public let proxyCount: Int
    public let proxyGroupCount: Int
    public let proxyProviderCount: Int
    public let ruleCount: Int
    public let ruleProviderCount: Int
    public let directRuleCount: Int
    public let proxyRuleCount: Int
    public let rejectRuleCount: Int
    public let requiresCountryMMDB: Bool
    public let requiresGeoSiteDatabase: Bool
    /// Mirrors the profile's top-level `ipv6` switch, which defaults to `false`
    /// exactly as the protocol core does. The tunnel must not claim the IPv6
    /// default route unless the profile states that its outbounds can carry
    /// IPv6; otherwise every IPv6 flow the system prefers is black-holed.
    public let allowsIPv6: Bool
    /// Nodes, rules and options the engine cannot use, counted over the
    /// whole profile (not only the displayed items).
    public let compatibility: ProfileCompatibilityReport
    /// Entries in `proxies` that are provider notices (remaining traffic,
    /// expiry, contact) rather than nodes. They are excluded from
    /// `proxyCount`; the names are kept so the UI can fold them into one
    /// subscription info bar instead of listing them as dead nodes.
    public let subscriptionNoticeNames: [String]

    public init(
        dns: DNSConfigurationSummary,
        proxies: [ProxyConfigurationSummary],
        proxyGroups: [ProxyGroupConfigurationSummary],
        proxyProviders: [ProviderConfigurationSummary],
        rules: [RuleConfigurationSummary],
        allRules: [RuleConfigurationSummary]? = nil,
        ruleProviders: [ProviderConfigurationSummary],
        proxyCount: Int,
        proxyGroupCount: Int,
        proxyProviderCount: Int,
        ruleCount: Int,
        ruleProviderCount: Int,
        directRuleCount: Int? = nil,
        proxyRuleCount: Int? = nil,
        rejectRuleCount: Int? = nil,
        requiresCountryMMDB: Bool = false,
        requiresGeoSiteDatabase: Bool = false,
        allowsIPv6: Bool = false,
        compatibility: ProfileCompatibilityReport = .fullySupported,
        subscriptionNoticeNames: [String] = []
    ) {
        self.dns = dns
        self.proxies = proxies
        self.proxyGroups = proxyGroups
        self.proxyProviders = proxyProviders
        self.rules = rules
        let fullRules = allRules ?? rules
        self.allRules = fullRules
        self.ruleProviders = ruleProviders
        self.proxyCount = proxyCount
        self.proxyGroupCount = proxyGroupCount
        self.proxyProviderCount = proxyProviderCount
        self.ruleCount = ruleCount
        self.ruleProviderCount = ruleProviderCount
        self.directRuleCount = directRuleCount ?? fullRules.filter { $0.target.uppercased() == "DIRECT" }.count
        self.rejectRuleCount = rejectRuleCount ?? fullRules.filter {
            let upper = $0.target.uppercased()
            return upper == "REJECT" || upper == "REJECT-DROP"
        }.count
        self.proxyRuleCount = proxyRuleCount ?? fullRules.filter {
            let upper = $0.target.uppercased()
            return upper != "DIRECT" && upper != "REJECT" && upper != "REJECT-DROP"
        }.count
        self.requiresCountryMMDB = requiresCountryMMDB
        self.requiresGeoSiteDatabase = requiresGeoSiteDatabase
        self.allowsIPv6 = allowsIPv6
        self.compatibility = compatibility
        self.subscriptionNoticeNames = subscriptionNoticeNames
    }
}

/// Why the engine cannot use a node. Each comes from the engine's own
/// capability list (`EngineCapabilities`).
public enum ProxyUnsupportedReason: Hashable, Sendable {
    case protocolType(String)
    case network(String)
    case plugin(String)
    /// A node option the engine does not implement and cannot connect without.
    case option(String)
}

/// What the engine would drop or ignore when loading a profile.
public struct ProfileCompatibilityReport: Equatable, Sendable {
    public struct UnsupportedProxies: Equatable, Sendable {
        public let reason: ProxyUnsupportedReason
        public let count: Int
        /// The first few node names, for display.
        public let examples: [String]

        public init(reason: ProxyUnsupportedReason, count: Int, examples: [String]) {
            self.reason = reason
            self.count = count
            self.examples = examples
        }
    }

    public struct UnsupportedRules: Equatable, Sendable {
        public let kind: String
        public let count: Int

        public init(kind: String, count: Int) {
            self.kind = kind
            self.count = count
        }
    }

    /// An option the engine ignores; the node still connects without it.
    public struct LimitedOption: Equatable, Sendable {
        public let option: String
        public let count: Int

        public init(option: String, count: Int) {
            self.option = option
            self.count = count
        }
    }

    public static let maximumExamples = 3
    public static let fullySupported = ProfileCompatibilityReport(
        unsupportedProxies: [], unsupportedRules: [], limitedOptions: []
    )

    /// In order of first appearance.
    public let unsupportedProxies: [UnsupportedProxies]
    public let unsupportedRules: [UnsupportedRules]
    public let limitedOptions: [LimitedOption]

    public init(
        unsupportedProxies: [UnsupportedProxies],
        unsupportedRules: [UnsupportedRules],
        limitedOptions: [LimitedOption]
    ) {
        self.unsupportedProxies = unsupportedProxies
        self.unsupportedRules = unsupportedRules
        self.limitedOptions = limitedOptions
    }

    public var unsupportedProxyCount: Int { unsupportedProxies.reduce(0) { $0 + $1.count } }
    public var unsupportedRuleCount: Int { unsupportedRules.reduce(0) { $0 + $1.count } }
    public var isFullySupported: Bool { unsupportedProxies.isEmpty && unsupportedRules.isEmpty }
}

public enum DNSResolutionMode: String, Equatable, Sendable {
    case normal
    case fakeIP
    case redirHost
    case unsupported
}

public enum DNSUpstreamTransport: String, CaseIterable, Equatable, Hashable,
    Sendable
{
    case udp
    case tcp
    case dnsOverTLS
    case dnsOverHTTPS
    case dhcp
    case unsupported
}

/// A bounded projection of the active profile's DNS behavior. It deliberately
/// retains no server address, hostname, path, query, interface, policy domain,
/// or Fake-IP filter value so diagnostics and accessibility descriptions cannot
/// disclose profile credentials or browsing policy.
public struct DNSConfigurationSummary: Equatable, Sendable {
    public let isPresent: Bool
    public let isEnabled: Bool
    public let allowsIPv6: Bool
    public let usesHosts: Bool
    public let respectsRules: Bool
    public let mode: DNSResolutionMode
    public let nameserverCount: Int
    public let fallbackCount: Int
    public let defaultNameserverCount: Int
    public let proxyNameserverCount: Int
    public let nameserverPolicyCount: Int
    public let fakeIPFilterCount: Int
    public let upstreamTransports: [DNSUpstreamTransport]
    public let hasExplicitFakeIPRange: Bool
    public let hasListener: Bool
    public let hasFallbackFilter: Bool
    public let hasEDNSClientSubnet: Bool
    public let hasExplicitIPv6: Bool

    public init(
        isPresent: Bool = false,
        isEnabled: Bool = false,
        allowsIPv6: Bool = false,
        usesHosts: Bool = true,
        respectsRules: Bool = false,
        mode: DNSResolutionMode = .normal,
        nameserverCount: Int = 0,
        fallbackCount: Int = 0,
        defaultNameserverCount: Int = 0,
        proxyNameserverCount: Int = 0,
        nameserverPolicyCount: Int = 0,
        fakeIPFilterCount: Int = 0,
        upstreamTransports: [DNSUpstreamTransport] = [],
        hasExplicitFakeIPRange: Bool = false,
        hasListener: Bool = false,
        hasFallbackFilter: Bool = false,
        hasEDNSClientSubnet: Bool = false,
        hasExplicitIPv6: Bool? = nil
    ) {
        self.isPresent = isPresent
        self.isEnabled = isEnabled
        self.allowsIPv6 = allowsIPv6
        self.usesHosts = usesHosts
        self.respectsRules = respectsRules
        self.mode = mode
        self.nameserverCount = nameserverCount
        self.fallbackCount = fallbackCount
        self.defaultNameserverCount = defaultNameserverCount
        self.proxyNameserverCount = proxyNameserverCount
        self.nameserverPolicyCount = nameserverPolicyCount
        self.fakeIPFilterCount = fakeIPFilterCount
        self.upstreamTransports = upstreamTransports
        self.hasExplicitFakeIPRange = hasExplicitFakeIPRange
        self.hasListener = hasListener
        self.hasFallbackFilter = hasFallbackFilter
        self.hasEDNSClientSubnet = hasEDNSClientSubnet
        self.hasExplicitIPv6 = hasExplicitIPv6 ?? allowsIPv6
    }
}

public struct ProxyConfigurationSummary: Identifiable, Equatable, Sendable {
    public enum Recognition: Equatable, Sendable {
        case recognized
        case requiresCoreValidation
        case incomplete
        /// The engine cannot load or connect this node.
        case unsupported(ProxyUnsupportedReason)

        /// Whether selecting the node can work at all.
        public var isUsable: Bool {
            switch self {
            case .recognized, .requiresCoreValidation: true
            case .incomplete, .unsupported: false
            }
        }
    }

    public let id: Int
    public let name: String
    public let protocolName: String
    public let transportName: String?
    public let dialerProxy: String?
    public let recognition: Recognition

    public init(
        id: Int,
        name: String,
        protocolName: String,
        transportName: String? = nil,
        dialerProxy: String? = nil,
        recognition: Recognition
    ) {
        self.id = id
        self.name = name
        self.protocolName = protocolName
        self.transportName = transportName
        self.dialerProxy = dialerProxy
        self.recognition = recognition
    }

    public var effectiveTransportName: String {
        if let transportName, !transportName.isEmpty {
            switch transportName.lowercased() {
            case "ws", "websocket": return "WS"
            case "httpupgrade": return "HTTPUpgrade"
            case "h2", "http": return "H2"
            case "grpc": return "gRPC"
            case "xhttp": return "XHTTP"
            default: return transportName.uppercased()
            }
        }
        switch protocolName.lowercased() {
        case "hysteria", "hysteria2", "tuic", "shadowquic", "juicity", "masque":
            return "QUIC"
        case "naive", "naiveproxy":
            return "H2"
        case "wireguard":
            return "UDP"
        default:
            return "TCP"
        }
    }

    public static func == (lhs: ProxyConfigurationSummary, rhs: ProxyConfigurationSummary) -> Bool {
        lhs.id == rhs.id
            && lhs.name == rhs.name
            && lhs.protocolName == rhs.protocolName
            && lhs.dialerProxy == rhs.dialerProxy
            && lhs.recognition == rhs.recognition
            && (lhs.transportName == nil || rhs.transportName == nil || lhs.transportName == rhs.transportName)
    }
}

/// One proxy-server socket from an already validated profile. This projection
/// is used only inside the Network Extension while constructing narrowly
/// scoped recursion exclusions. Callers must not log or persist these values.
public struct ProfileUpstreamEndpoint: Equatable, Hashable, Sendable {
    public let host: String
    public let port: UInt16

    public init(host: String, port: UInt16) {
        self.host = host
        self.port = port
    }
}

public enum ProfileUpstreamEndpointInspector {
    public static let maximumEndpoints =
        ProfileConfigurationInspector.maximumDisplayedItemsPerSection

    public static func inspect(yaml: String) -> [ProfileUpstreamEndpoint] {
        var parser = Parser(yaml: yaml)
        return parser.parseUpstreamEndpoints()
    }
}

public enum ProfileNamedEndpointInspector {
    public static func inspect(yaml: String) -> [String: ProfileUpstreamEndpoint] {
        var parser = Parser(yaml: yaml)
        return parser.parseNamedEndpoints()
    }
}

public enum ProfileHostsInspector {
    public static func inspect(yaml: String) -> [String: String] {
        var parser = Parser(yaml: yaml)
        return parser.parseHosts()
    }

    public static func resolveAlias(_ host: String, in hosts: [String: String]) -> String {
        var current = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var hops = 0
        while hops < 8 {
            if let direct = hosts[current] {
                current = direct.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                hops += 1
                continue
            }
            if let rootPlus = hosts["+." + current] {
                current = rootPlus.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                hops += 1
                continue
            }
            if let dotIndex = current.firstIndex(of: ".") {
                let wildcard = "*" + current[dotIndex...]
                if let target = hosts[wildcard] {
                    current = target.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    hops += 1
                    continue
                }
            }
            var suffixCursor = current[...]
            var matchedPlusTarget: String?
            while let dotIndex = suffixCursor.firstIndex(of: ".") {
                let plusPattern = "+" + suffixCursor[dotIndex...]
                if let target = hosts[plusPattern] {
                    matchedPlusTarget = target
                    break
                }
                suffixCursor = suffixCursor[suffixCursor.index(after: dotIndex)...]
            }
            if let target = matchedPlusTarget {
                current = target.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                hops += 1
                continue
            }
            break
        }
        return current
    }
}

public struct ProxyGroupConfigurationSummary: Identifiable, Equatable, Sendable {
    public let id: Int
    public let name: String
    public let strategy: String
    public let memberCount: Int
    /// Bounded inline members are a disconnected-state hint only. The live
    /// Network Extension selector snapshot remains authoritative because
    /// provider-backed groups can expand to a different runtime membership.
    public let members: [String]
    public let loadBalanceStrategy: String?
    public let intervalSeconds: Int?
    public let toleranceMilliseconds: Int?

    public init(
        id: Int,
        name: String,
        strategy: String,
        memberCount: Int,
        members: [String] = [],
        loadBalanceStrategy: String? = nil,
        intervalSeconds: Int? = nil,
        toleranceMilliseconds: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.strategy = strategy
        self.memberCount = memberCount
        self.members = members
        self.loadBalanceStrategy = loadBalanceStrategy
        self.intervalSeconds = intervalSeconds
        self.toleranceMilliseconds = toleranceMilliseconds
    }
}

public struct ProviderConfigurationSummary: Identifiable, Equatable, Sendable {
    public let id: Int
    public let name: String
    public let sourceType: String
    public let behavior: String?
    public let format: String?
    public let intervalSeconds: Int?
    public let referencedRuleCount: Int
    public let referencedTargets: [String]

    public init(
        id: Int,
        name: String,
        sourceType: String,
        behavior: String? = nil,
        format: String? = nil,
        intervalSeconds: Int? = nil,
        referencedRuleCount: Int = 0,
        referencedTargets: [String] = []
    ) {
        self.id = id
        self.name = name
        self.sourceType = sourceType
        self.behavior = behavior
        self.format = format
        self.intervalSeconds = intervalSeconds
        self.referencedRuleCount = referencedRuleCount
        self.referencedTargets = referencedTargets
    }

    public static func == (lhs: ProviderConfigurationSummary, rhs: ProviderConfigurationSummary) -> Bool {
        lhs.id == rhs.id
            && lhs.name == rhs.name
            && lhs.sourceType == rhs.sourceType
            && (lhs.behavior == nil || rhs.behavior == nil || lhs.behavior == rhs.behavior)
            && (lhs.format == nil || rhs.format == nil || lhs.format == rhs.format)
            && (lhs.intervalSeconds == nil || rhs.intervalSeconds == nil || lhs.intervalSeconds == rhs.intervalSeconds)
            && (lhs.referencedTargets.isEmpty || rhs.referencedTargets.isEmpty || lhs.referencedTargets == rhs.referencedTargets)
    }
}

public struct RuleConfigurationSummary: Identifiable, Equatable, Sendable {
    public let id: Int
    public let order: Int
    public let kind: String
    public let criteria: String?
    public let target: String
    public let isCustom: Bool
    public let noResolve: Bool

    public init(
        id: Int,
        order: Int,
        kind: String,
        criteria: String?,
        target: String,
        isCustom: Bool = false,
        noResolve: Bool = false
    ) {
        self.id = id
        self.order = order
        self.kind = kind
        self.criteria = criteria
        self.target = target
        self.isCustom = isCustom
        self.noResolve = noResolve
    }

    public var overrideCustomRuleKind: CustomRuleKind? {
        guard let criteria, !criteria.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        switch kind.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "DOMAIN": return .domain
        case "DOMAIN-SUFFIX": return .domainSuffix
        case "DOMAIN-KEYWORD": return .domainKeyword
        case "IP-CIDR": return .ipCIDR
        case "IP-CIDR6": return .ipCIDR6
        case "GEOIP": return .geoIP
        case "GEOSITE": return .geoSite
        case "DST-PORT": return .dstPort
        default: return nil
        }
    }

    public func makeCustomRuleOverride(target: CustomRuleTarget) -> CustomRule? {
        guard let customKind = overrideCustomRuleKind,
              let criteria = criteria?.trimmingCharacters(in: .whitespacesAndNewlines),
              !criteria.isEmpty else {
            return nil
        }
        return CustomRule(
            kind: customKind,
            value: criteria,
            target: target,
            noResolve: noResolve,
            isEnabled: true
        )
    }
}

public struct RouteMatchResult: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let matchedRule: RuleConfigurationSummary
    public let reason: String
    public let order: Int
    public let target: String

    public var isCustomRule: Bool {
        matchedRule.isCustom
    }

    public init(
        id: UUID = UUID(),
        matchedRule: RuleConfigurationSummary,
        reason: String,
        order: Int,
        target: String
    ) {
        self.id = id
        self.matchedRule = matchedRule
        self.reason = reason
        self.order = order
        self.target = target
    }
}

/// A destination-only preview cannot resolve runtime DNS, Geo databases,
/// providers, source metadata, or the member selected by an outbound group.
public enum RouteMatchAssessment: Equatable, Sendable {
    case matched(RouteMatchResult)
    case indeterminate(ruleOrder: Int?)
    case noMatch
    case invalidDestination
}

public enum RouteMatchEngine {
    public static func evaluate(
        destination: String,
        against rules: [RuleConfigurationSummary],
        totalRuleCount: Int? = nil,
        geoSiteData: Data? = nil,
        network: String? = nil,
        processName: String? = nil,
        processPath: String? = nil,
        asnLookup: ((String) -> String?)? = nil
    ) -> RouteMatchResult? {
        if case let .matched(result) = assess(
            destination: destination,
            against: rules,
            totalRuleCount: totalRuleCount,
            geoSiteData: geoSiteData,
            network: network,
            processName: processName,
            processPath: processPath,
            asnLookup: asnLookup
        ) {
            return result
        }
        return nil
    }

    public static func isLoopbackOrLocalhostDestination(_ destination: String) -> Bool {
        guard let parsed = destinationHostAndPort(destination) else { return false }
        let host = parsed.host
        let address = addressBytes(host)
        return isLoopbackHostOrAddress(host: host, address: address)
    }

    private static func isLoopbackHostOrAddress(host: String, address: [UInt8]?) -> Bool {
        if let address {
            if address.count == 4 {
                return address[0] == 127 || address == [0, 0, 0, 0]
            }
            if address.count == 16 {
                let isLoopbackOrUnspecified = address.dropLast().allSatisfy({ $0 == 0 })
                    && (address[15] == 0 || address[15] == 1)
                let isIPv4MappedLoopbackOrUnspecified = address.prefix(10).allSatisfy({ $0 == 0 })
                    && address[10] == 0xff
                    && address[11] == 0xff
                    && (address[12] == 127
                        || (address[12] == 0 && address[13] == 0 && address[14] == 0 && address[15] == 0))
                return isLoopbackOrUnspecified || isIPv4MappedLoopbackOrUnspecified
            }
            return false
        }
        let normalized = host.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
        return normalized == "localhost" || normalized.hasSuffix(".localhost")
    }

    private static func syntheticLoopbackResult(host: String, address: [UInt8]?) -> RouteMatchResult {
        let kind: String
        let criteria: String
        let noResolve: Bool
        if let address {
            kind = address.count == 16 ? "IP-CIDR6" : "IP-CIDR"
            criteria = address.count == 16 ? "::1/128" : "127.0.0.0/8"
            noResolve = true
        } else if host.lowercased() == "localhost" {
            kind = "DOMAIN"
            criteria = "localhost"
            noResolve = false
        } else {
            kind = "DOMAIN-SUFFIX"
            criteria = "localhost"
            noResolve = false
        }
        return RouteMatchResult(
            matchedRule: RuleConfigurationSummary(
                id: -1,
                order: 0,
                kind: kind,
                criteria: criteria,
                target: "DIRECT",
                isCustom: false,
                noResolve: noResolve
            ),
            reason: "Built-in loopback protection (RFC 6761 / 127.0.0.0/8 / ::1)",
            order: 0,
            target: "DIRECT"
        )
    }

    public static func assess(
        destination: String,
        against rules: [RuleConfigurationSummary],
        totalRuleCount: Int? = nil,
        geoSiteData: Data? = nil,
        network: String? = nil,
        processName: String? = nil,
        processPath: String? = nil,
        asnLookup: ((String) -> String?)? = nil
    ) -> RouteMatchAssessment {
        guard let parsed = destinationHostAndPort(destination) else { return .invalidDestination }
        let host = parsed.host
        let port = parsed.port
        let effectiveNetwork = normalizedNetwork(network) ?? parsed.schemeNetwork
        let address = addressBytes(host)
        let isLoopback = isLoopbackHostOrAddress(host: host, address: address)
        for rule in rules {
            let kind = rule.kind.uppercased()
            let rawCriteria = rule.criteria?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let evaluation = evaluateRule(
                kind: kind,
                rawCriteria: rawCriteria,
                noResolve: rule.noResolve,
                host: host,
                address: address,
                port: port,
                network: effectiveNetwork,
                processName: processName,
                processPath: processPath,
                geoSiteData: geoSiteData,
                asnLookup: asnLookup
            ) else {
                // An earlier rule that requires runtime state could match in the core.
                return isLoopback
                    ? .matched(syntheticLoopbackResult(host: host, address: address))
                    : .indeterminate(ruleOrder: rule.order)
            }
            if evaluation {
                let normalizedTarget = rule.target.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if isLoopback && normalizedTarget != "DIRECT" && normalizedTarget != "REJECT" {
                    return .matched(syntheticLoopbackResult(host: host, address: address))
                }
                let reason = rule.isCustom
                    ? "Matched highest-priority custom rule"
                    : "Matched destination preview rule"
                return .matched(RouteMatchResult(
                    matchedRule: rule,
                    reason: reason,
                    order: rule.order,
                    target: rule.target
                ))
            }
        }
        if isLoopback {
            return .matched(syntheticLoopbackResult(host: host, address: address))
        }
        if let totalRuleCount, totalRuleCount > rules.count {
            return .indeterminate(ruleOrder: nil)
        }
        return .noMatch
    }

    private static func evaluateRule(
        kind: String,
        rawCriteria: String?,
        noResolve: Bool,
        host: String,
        address: [UInt8]?,
        port: UInt16?,
        network: String?,
        processName: String?,
        processPath: String?,
        geoSiteData: Data?,
        asnLookup: ((String) -> String?)?
    ) -> Bool? {
        let criteria = rawCriteria?.lowercased()
        switch kind {
        case "MATCH", "FINAL":
            return true
        case "AETHER-APP":
            // Depends on the app making the request; the tester asks
            // about a destination alone, as for an app without a rule.
            return false
        case "PROCESS-NAME":
            guard let rawCriteria, !rawCriteria.isEmpty, !rawCriteria.contains("/") else { return nil }
            if let candidate = normalizedProcessBasename(processName: processName, processPath: processPath) {
                return candidate == rawCriteria
            }
            return false
        case "PROCESS-PATH":
            guard let rawCriteria, rawCriteria.hasPrefix("/"), rawCriteria.count > 1 else { return nil }
            if let trimmedPath = processPath?.trimmingCharacters(in: .whitespacesAndNewlines),
               !trimmedPath.isEmpty {
                return trimmedPath == rawCriteria
            }
            if let trimmedName = processName?.trimmingCharacters(in: .whitespacesAndNewlines),
               !trimmedName.isEmpty {
                let expectedBase = (rawCriteria as NSString).lastPathComponent
                let candidateBase = (trimmedName as NSString).lastPathComponent
                if candidateBase != expectedBase {
                    return false
                }
                return nil
            }
            return false
        case "NETWORK":
            guard let criteria, criteria == "tcp" || criteria == "udp" else { return nil }
            guard let network else { return nil }
            return network == criteria
        case "DOMAIN", "DOMAIN-SUFFIX", "DOMAIN-KEYWORD":
            guard let criteria, !criteria.isEmpty else { return nil }
            if address != nil { return false }
            if kind == "DOMAIN" { return host == criteria }
            if kind == "DOMAIN-SUFFIX" {
                return host == criteria || host.hasSuffix("." + criteria)
            }
            return host.contains(criteria)
        case "DOMAIN-WILDCARD":
            guard let criteria, !criteria.isEmpty, isValidDomainWildcardPattern(criteria) else { return nil }
            if address != nil { return false }
            return matchesDomainWildcard(pattern: criteria, against: host)
        case "DOMAIN-REGEX":
            guard let rawCriteria, !rawCriteria.isEmpty else { return nil }
            if address != nil { return false }
            guard containsRegexMetacharacters(rawCriteria),
                  let regex = try? NSRegularExpression(pattern: rawCriteria, options: [.caseInsensitive]) else {
                return nil
            }
            let range = NSRange(host.startIndex..<host.endIndex, in: host)
            return regex.firstMatch(in: host, options: [], range: range) != nil
        case "IP-CIDR", "IP-CIDR6":
            guard let criteria, isValidCIDR(criteria) else { return nil }
            if let address {
                return matchesCIDR(address: address, cidr: criteria)
            }
            // A `no-resolve` IP rule never triggers DNS resolution in
            // the core and therefore never matches a domain name.
            // Without `no-resolve`, a hostname may resolve into this subnet.
            return noResolve ? false : nil
        case "GEOIP":
            guard let criteria, !criteria.isEmpty else { return nil }
            if let address {
                if criteria == "private" || criteria == "lan" {
                    return isPrivateAddress(address)
                }
                return nil
            }
            return noResolve ? false : nil
        case "IP-ASN":
            guard let expectedASN = normalizedASN(criteria) else { return nil }
            if address != nil {
                guard let asnLookup,
                      let resolvedRaw = asnLookup(host)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !resolvedRaw.isEmpty,
                      let resolvedASN = normalizedASN(resolvedRaw) else {
                    return nil
                }
                return resolvedASN == expectedASN
            }
            return noResolve ? false : nil
        case "DST-PORT":
            guard let criteria, let rulePort = UInt16(criteria), rulePort > 0,
                  let destinationPort = port else {
                return nil
            }
            return destinationPort == rulePort
        case "GEOSITE":
            guard let criteria, !criteria.isEmpty else { return nil }
            if address != nil { return false }
            guard let geoSiteData else { return nil }
            return GeoSiteCategoryIndex.matches(
                domain: host,
                ruleValue: criteria,
                in: geoSiteData
            )
        case "AND":
            guard let rawCriteria, !rawCriteria.isEmpty else { return nil }
            return evaluateLogicalComposite(
                rawCriteria,
                isConjunction: true,
                host: host,
                address: address,
                port: port,
                network: network,
                processName: processName,
                processPath: processPath,
                geoSiteData: geoSiteData,
                asnLookup: asnLookup
            )
        case "OR":
            guard let rawCriteria, !rawCriteria.isEmpty else { return nil }
            return evaluateLogicalComposite(
                rawCriteria,
                isConjunction: false,
                host: host,
                address: address,
                port: port,
                network: network,
                processName: processName,
                processPath: processPath,
                geoSiteData: geoSiteData,
                asnLookup: asnLookup
            )
        case "NOT":
            guard let rawCriteria, !rawCriteria.isEmpty else { return nil }
            let clauses = extractParenthesizedClauses(rawCriteria)
            guard clauses.count == 1,
                  let subResult = evaluateCompositeClause(
                    clauses[0],
                    host: host,
                    address: address,
                    port: port,
                    network: network,
                    processName: processName,
                    processPath: processPath,
                    geoSiteData: geoSiteData,
                    asnLookup: asnLookup
                  ) else {
                return nil
            }
            return !subResult
        default:
            return nil
        }
    }

    private static func evaluateLogicalComposite(
        _ rawCriteria: String,
        isConjunction: Bool,
        host: String,
        address: [UInt8]?,
        port: UInt16?,
        network: String?,
        processName: String?,
        processPath: String?,
        geoSiteData: Data?,
        asnLookup: ((String) -> String?)?
    ) -> Bool? {
        let clauses = extractParenthesizedClauses(rawCriteria)
        guard !clauses.isEmpty else { return nil }
        var hasIndeterminate = false
        for clause in clauses {
            let result = evaluateCompositeClause(
                clause,
                host: host,
                address: address,
                port: port,
                network: network,
                processName: processName,
                processPath: processPath,
                geoSiteData: geoSiteData,
                asnLookup: asnLookup
            )
            if isConjunction {
                if result == false { return false }
                if result == nil { hasIndeterminate = true }
            } else {
                if result == true { return true }
                if result == nil { hasIndeterminate = true }
            }
        }
        if hasIndeterminate { return nil }
        return isConjunction
    }

    private static func evaluateCompositeClause(
        _ rawClause: String,
        host: String,
        address: [UInt8]?,
        port: UInt16?,
        network: String?,
        processName: String?,
        processPath: String?,
        geoSiteData: Data?,
        asnLookup: ((String) -> String?)?
    ) -> Bool? {
        var inner = rawClause.trimmingCharacters(in: .whitespacesAndNewlines)
        while let unwrapped = stripOuterMatchingParensIfWhole(inner) {
            inner = unwrapped.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !inner.isEmpty else { return nil }
        let parts = splitTopLevelCommas(inner)
        guard let rawKind = parts.first?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawKind.isEmpty else {
            return nil
        }
        let kind = rawKind.uppercased()
        if parts.count < 2 {
            return nil
        }
        let rawSubCriteria: String
        let subNoResolve: Bool
        if kind == "AND" || kind == "OR" || kind == "NOT" {
            rawSubCriteria = parts.dropFirst().joined(separator: ",")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            subNoResolve = false
        } else {
            var criteriaParts = Array(parts.dropFirst())
            if criteriaParts.count >= 2,
               criteriaParts.last?.trimmingCharacters(in: .whitespacesAndNewlines)
                   .caseInsensitiveCompare("no-resolve") == .orderedSame {
                subNoResolve = true
                criteriaParts.removeLast()
            } else {
                subNoResolve = false
            }
            rawSubCriteria = criteriaParts.joined(separator: ",")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return evaluateRule(
            kind: kind,
            rawCriteria: rawSubCriteria,
            noResolve: subNoResolve,
            host: host,
            address: address,
            port: port,
            network: network,
            processName: processName,
            processPath: processPath,
            geoSiteData: geoSiteData,
            asnLookup: asnLookup
        )
    }

    private static func normalizedNetwork(_ network: String?) -> String? {
        guard let normalized = network?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              normalized == "tcp" || normalized == "udp" else {
            return nil
        }
        return normalized
    }

    private static func normalizedProcessBasename(
        processName: String?,
        processPath: String?
    ) -> String? {
        if let trimmedName = processName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !trimmedName.isEmpty {
            return (trimmedName as NSString).lastPathComponent
        }
        if let trimmedPath = processPath?.trimmingCharacters(in: .whitespacesAndNewlines),
           !trimmedPath.isEmpty {
            return (trimmedPath as NSString).lastPathComponent
        }
        return nil
    }

    private static func isValidDomainWildcardPattern(_ pattern: String) -> Bool {
        guard !pattern.isEmpty, pattern.count <= 253 else { return false }
        if pattern.contains("/") || pattern.contains(":") || pattern.contains(",")
            || pattern.contains(where: \.isWhitespace) {
            return false
        }
        let allowed: Set<Character> = ["*", "?", "+", ".", "-", "_"]
        return pattern.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || allowed.contains($0)) }
            && pattern.contains(where: { $0.isLetter || $0.isNumber || $0 == "*" || $0 == "?" })
    }

    private static func matchesDomainWildcard(pattern: String, against host: String) -> Bool {
        var regexPattern = "^"
        var idx = pattern.startIndex
        while idx < pattern.endIndex {
            let ch = pattern[idx]
            if ch == "*" {
                let next = pattern.index(after: idx)
                if next < pattern.endIndex && pattern[next] == "*" {
                    regexPattern += ".*"
                    idx = pattern.index(after: next)
                    continue
                } else {
                    regexPattern += "[^.]*"
                }
            } else if ch == "?" {
                regexPattern += "[^.]"
            } else if ch == "+" {
                regexPattern += "[^.]+"
            } else {
                regexPattern += NSRegularExpression.escapedPattern(for: String(ch))
            }
            idx = pattern.index(after: idx)
        }
        regexPattern += "$"
        guard let regex = try? NSRegularExpression(pattern: regexPattern, options: [.caseInsensitive]) else {
            return false
        }
        let range = NSRange(host.startIndex..<host.endIndex, in: host)
        return regex.firstMatch(in: host, options: [], range: range) != nil
    }

    private static func containsRegexMetacharacters(_ pattern: String) -> Bool {
        let metacharacters: Set<Character> = ["^", "$", "\\", ".", "*", "+", "?", "[", "]", "(", ")", "{", "}", "|"]
        return pattern.contains { metacharacters.contains($0) }
    }

    private static func normalizedASN(_ raw: String?) -> UInt32? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            return nil
        }
        if text.lowercased().hasPrefix("as") {
            text = String(text.dropFirst(2))
        }
        guard !text.isEmpty,
              text.allSatisfy({ $0.isASCII && $0.isNumber }),
              let value = UInt32(text),
              value > 0 else {
            return nil
        }
        return value
    }

    private static func extractParenthesizedClauses(_ raw: String) -> [String] {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("("), trimmed.hasSuffix(")") else { return [] }
        if let inner = stripOuterMatchingParensIfWhole(trimmed) {
            let split = splitTopLevelCommas(inner)
            if split.count >= 2 || (split.count == 1 && split[0].trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("(")) {
                trimmed = inner
            }
        }
        let parts = splitTopLevelCommas(trimmed)
        let clauses = parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !clauses.isEmpty, clauses.allSatisfy({ $0.hasPrefix("(") && $0.hasSuffix(")") }) else {
            return []
        }
        return clauses
    }

    private static func stripOuterMatchingParensIfWhole(_ text: String) -> String? {
        guard text.hasPrefix("("), text.hasSuffix(")") else { return nil }
        var depth = 0
        for (offset, ch) in text.enumerated() {
            if ch == "(" { depth += 1 }
            else if ch == ")" {
                depth -= 1
                if depth == 0 {
                    if offset == text.count - 1 {
                        return String(text.dropFirst().dropLast())
                    }
                    return nil
                }
            }
        }
        return nil
    }

    private static func splitTopLevelCommas(_ text: String) -> [String] {
        var result: [String] = []
        var current = ""
        var depth = 0
        for ch in text {
            if ch == "(" { depth += 1 }
            else if ch == ")" { depth = max(0, depth - 1) }
            else if ch == ",", depth == 0 {
                result.append(current)
                current = ""
                continue
            }
            current.append(ch)
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }

    private static func destinationHostAndPort(_ destination: String) -> (host: String, port: UInt16?, schemeNetwork: String?)? {
        let raw = destination.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !raw.isEmpty, !raw.contains(where: { $0.isWhitespace }) else { return nil }
        if addressBytes(raw) != nil { return (raw, nil, nil) }
        let hasExplicitScheme = raw.contains("://")
        let value = hasExplicitScheme ? raw : "https://" + raw
        guard let url = URLComponents(string: value),
              url.user == nil, url.password == nil,
              var host = url.host, !host.isEmpty else { return nil }
        if host.hasPrefix("["), host.hasSuffix("]") {
            host = String(host.dropFirst().dropLast())
            guard addressBytes(host) != nil else { return nil }
        }
        if host.hasSuffix(".") { host.removeLast() }
        guard !host.isEmpty, !host.contains(":") || addressBytes(host) != nil else { return nil }

        let port: UInt16?
        if let explicitPort = url.port {
            guard (1...65_535).contains(explicitPort) else { return nil }
            port = UInt16(explicitPort)
        } else if hasExplicitScheme {
            switch url.scheme?.lowercased() {
            case "https", "wss": port = 443
            case "http", "ws": port = 80
            default: port = nil
            }
        } else {
            port = nil
        }

        let schemeNetwork: String?
        if hasExplicitScheme {
            switch url.scheme?.lowercased() {
            case "http", "ws", "wss", "tcp":
                schemeNetwork = "tcp"
            case "udp":
                schemeNetwork = "udp"
            default:
                schemeNetwork = nil
            }
        } else {
            schemeNetwork = nil
        }
        return (host, port, schemeNetwork)
    }

    private static func addressBytes(_ text: String) -> [UInt8]? {
        var ipv4 = in_addr()
        if text.withCString({ inet_pton(AF_INET, $0, &ipv4) }) == 1 {
            return withUnsafeBytes(of: ipv4) { Array($0) }
        }
        var ipv6 = in6_addr()
        if text.withCString({ inet_pton(AF_INET6, $0, &ipv6) }) == 1 {
            return withUnsafeBytes(of: ipv6) { Array($0) }
        }
        return nil
    }

    private static func isValidCIDR(_ cidr: String) -> Bool {
        let parts = cidr.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, let network = addressBytes(String(parts[0])),
              let prefix = Int(parts[1]), (0...network.count * 8).contains(prefix) else { return false }
        return true
    }

    private static func matchesCIDR(address: [UInt8], cidr: String) -> Bool? {
        let parts = cidr.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, let network = addressBytes(String(parts[0])),
              let prefix = Int(parts[1]), (0...network.count * 8).contains(prefix) else { return nil }
        guard address.count == network.count else { return false }
        for index in 0..<network.count {
            let bits = min(8, max(0, prefix - index * 8))
            let mask: UInt8 = bits == 0 ? 0 : UInt8.max << (8 - bits)
            if address[index] & mask != network[index] & mask { return false }
        }
        return true
    }

    private static func isPrivateAddress(_ address: [UInt8]) -> Bool {
        if address.count == 4 {
            return address[0] == 10
                || address[0] == 127
                || address[0] == 0
                || (address[0] == 169 && address[1] == 254)
                || (address[0] == 172 && (16...31).contains(address[1]))
                || (address[0] == 192 && address[1] == 168)
        }
        if address.count == 16 {
            let isLoopbackOrUnspecified = address.dropLast().allSatisfy({ $0 == 0 })
                && (address[15] == 0 || address[15] == 1)
            let isUniqueLocal = (address[0] & 0xfe) == 0xfc
            let isLinkLocal = address[0] == 0xfe && (address[1] & 0xc0) == 0x80
            return isLoopbackOrUnspecified || isUniqueLocal || isLinkLocal
        }
        return false
    }
}

/// Produces a bounded, non-secret UI projection of an already imported profile.
/// The protocol core remains authoritative for semantic validation.
public enum ProfileConfigurationInspector {
    public static let maximumDisplayedItemsPerSection = 500
    public static let maximumEvaluatedRules = 16_384

    public static func inspect(
        yaml: String,
        customRules: [CustomRule] = [],
        remoteRules: [String] = []
    ) -> ProfileConfigurationSummary {
        var parser = Parser(
            yaml: yaml,
            customRules: customRules,
            remoteRules: remoteRules
        )
        return parser.parse()
    }
}

/// Accumulates the compatibility report over every node and rule.
private struct CompatibilityBuilder {
    private var proxies: [ProxyUnsupportedReason: (order: Int, count: Int, examples: [String])] = [:]
    private var rules: [String: (order: Int, count: Int)] = [:]
    private var options: [String: (order: Int, count: Int)] = [:]
    private var order = 0

    mutating func record(item: Parser.CompatibilityItem, recognition: ProxyConfigurationSummary.Recognition) {
        order += 1
        if case let .unsupported(reason) = recognition {
            var entry = proxies[reason] ?? (order, 0, [])
            entry.count += 1
            if entry.examples.count < ProfileCompatibilityReport.maximumExamples, !item.name.isEmpty {
                entry.examples.append(item.name)
            }
            proxies[reason] = entry
            return
        }
        guard recognition.isUsable else { return }
        // client-fingerprint (Chrome ClientHello) and smux (sing-mux) are
        // applied by the engine, so no option is limited at present.
    }

    mutating func record(ruleKind: String) {
        let kind = ruleKind.uppercased()
        guard !EngineCapabilities.ruleTypes.contains(kind) else { return }
        order += 1
        var entry = rules[kind] ?? (order, 0)
        entry.count += 1
        rules[kind] = entry
    }

    mutating func count(option: String) {
        order += 1
        var entry = options[option] ?? (order, 0)
        entry.count += 1
        options[option] = entry
    }

    var report: ProfileCompatibilityReport {
        ProfileCompatibilityReport(
            unsupportedProxies: proxies.sorted { $0.value.order < $1.value.order }.map {
                .init(reason: $0.key, count: $0.value.count, examples: $0.value.examples)
            },
            unsupportedRules: rules.sorted { $0.value.order < $1.value.order }.map {
                .init(kind: $0.key, count: $0.value.count)
            },
            limitedOptions: options.sorted { $0.value.order < $1.value.order }.map {
                .init(option: $0.key, count: $0.value.count)
            }
        )
    }
}

private struct Parser {
    /// The fields of a node the compatibility report reads.
    fileprivate typealias CompatibilityItem = Item

    private enum Section: String {
        case dns
        case proxies
        case proxyGroups = "proxy-groups"
        case proxyProviders = "proxy-providers"
        case rules
        case ruleProviders = "rule-providers"
        case hosts
    }

    fileprivate struct Item {
        var name = ""
        var type = ""
        var server = ""
        var port = ""
        var network = ""
        var plugin = ""
        var encryption = ""
        var dialerProxy: String?
        var behavior: String?
        var format: String?
        var intervalSeconds: Int?
        var toleranceMilliseconds: Int?
        var loadBalanceStrategy: String?
        var members: [String] = []
        var includeAll = false
        var filterPattern: String?
        var excludeFilterPattern: String?
    }

    private struct GroupFilterSpec {
        let groupIndex: Int
        let includeAll: Bool
        let filterPattern: String?
        let excludeFilterPattern: String?
        let explicitMembers: [String]
    }

    private struct PendingRule {
        let indent: Int
        var value: String
        var quote: Character?
        var emptyLines = 0
    }

    private struct DNSBuilder {
        var isPresent = false
        var isEnabled = false
        var allowsIPv6 = false
        var usesHosts = true
        var respectsRules = false
        var mode = DNSResolutionMode.normal
        var nameserverCount = 0
        var fallbackCount = 0
        var defaultNameserverCount = 0
        var proxyNameserverCount = 0
        var nameserverPolicyCount = 0
        var fakeIPFilterCount = 0
        var upstreamTransports: Set<DNSUpstreamTransport> = []
        var hasExplicitFakeIPRange = false
        var hasListener = false
        var hasFallbackFilter = false
        var hasEDNSClientSubnet = false
        var hasExplicitIPv6 = false

        var summary: DNSConfigurationSummary {
            DNSConfigurationSummary(
                isPresent: isPresent,
                isEnabled: isEnabled,
                allowsIPv6: allowsIPv6,
                usesHosts: usesHosts,
                respectsRules: respectsRules,
                mode: mode,
                nameserverCount: nameserverCount,
                fallbackCount: fallbackCount,
                defaultNameserverCount: defaultNameserverCount,
                proxyNameserverCount: proxyNameserverCount,
                nameserverPolicyCount: nameserverPolicyCount,
                fakeIPFilterCount: fakeIPFilterCount,
                upstreamTransports: DNSUpstreamTransport.allCases.filter {
                    upstreamTransports.contains($0)
                },
                hasExplicitFakeIPRange: hasExplicitFakeIPRange,
                hasListener: hasListener,
                hasFallbackFilter: hasFallbackFilter,
                hasEDNSClientSubnet: hasEDNSClientSubnet,
                hasExplicitIPv6: hasExplicitIPv6
            )
        }
    }

    private let lines: [String]
    private let jsonObject: [String: Any]?
    private var section: Section?
    private var itemIndent: Int?
    private var itemFieldIndent: Int?
    private var item: Item?
    private var providerIndent: Int?
    private var providerFieldIndent: Int?
    private var provider: Item?
    private var readingMembers = false
    private var dns = DNSBuilder()
    private var dnsFieldIndent: Int?
    private var dnsNestedField: String?
    private var dnsFallbackFilterSubfield: String?
    private var pendingRule: PendingRule?

    private var proxies: [ProxyConfigurationSummary] = []
    private var allProxyNames: [String] = []
    private var deferredGroupFilters: [GroupFilterSpec] = []
    private var upstreamEndpoints: [ProfileUpstreamEndpoint] = []
    private var namedEndpoints: [String: ProfileUpstreamEndpoint] = [:]
    private var hosts: [String: String] = [:]
    private var groups: [ProxyGroupConfigurationSummary] = []
    private var proxyProviders: [ProviderConfigurationSummary] = []
    private var rules: [RuleConfigurationSummary] = []
    private var allRules: [RuleConfigurationSummary] = []
    private var ruleProviders: [ProviderConfigurationSummary] = []
    private var proxyCount = 0
    private var subscriptionNoticeNames: [String] = []
    private var proxyGroupCount = 0
    private var proxyProviderCount = 0
    private var ruleCount = 0
    private var ruleProviderCount = 0
    private var directRuleCount = 0
    private var proxyRuleCount = 0
    private var rejectRuleCount = 0
    private var requiresCountryMMDB = false
    private var requiresGeoSiteDatabase = false
    private var allowsIPv6 = false
    private var compatibility = CompatibilityBuilder()
    private let customRuleSignatures: Set<String>
    private let prependedRules: [String]
    private var ruleSetReferences: [String: (count: Int, targets: [String])] = [:]

    init(yaml: String, customRules: [CustomRule] = [], remoteRules: [String] = []) {
        var sigs = Set<String>()
        var prepended: [String] = []
        let compactYAML = yaml.filter { !$0.isWhitespace }.uppercased()
        for rule in customRules where rule.isEnabled {
            let line = rule.toClashRuleString()
            let sig = line.filter { !$0.isWhitespace }.uppercased()
            sigs.insert(sig)
            if !compactYAML.contains(sig) {
                prepended.append(line)
            }
        }
        for remote in remoteRules {
            let trimmed = remote.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let sig = trimmed.filter { !$0.isWhitespace }.uppercased()
            if !compactYAML.contains(sig) {
                prepended.append(trimmed)
            }
        }
        self.customRuleSignatures = sigs
        self.prependedRules = prepended

        // A complete JSON mapping is also a valid profile. Decode it before
        // the line-oriented YAML projection so compact and pretty JSON have
        // the same summary and recursion exclusions. Import validation still
        // owns the size/cancellation checks; the core owns semantic validation.
        if yaml.first(where: { !$0.isWhitespace }) == "{",
           let object = try? JSONSerialization.jsonObject(with: Data(yaml.utf8))
                as? [String: Any] {
            jsonObject = object
            lines = []
        } else {
            jsonObject = nil
            // CRLF is one YAML line break, not an empty paragraph between
            // content lines in a folded scalar.
            lines = yaml.replacingOccurrences(of: "\r\n", with: "\n")
                .components(separatedBy: .newlines)
        }
    }

    mutating func parse() -> ProfileConfigurationSummary {
        parseDocument()
        return summary
    }

    mutating func parseUpstreamEndpoints() -> [ProfileUpstreamEndpoint] {
        parseDocument()
        return upstreamEndpoints
    }

    mutating func parseNamedEndpoints() -> [String: ProfileUpstreamEndpoint] {
        parseDocument()
        return namedEndpoints
    }

    mutating func parseHosts() -> [String: String] {
        parseDocument()
        return hosts
    }

    private mutating func parseDocument() {
        for prepended in prependedRules {
            appendRule(prepended)
        }
        if let jsonObject {
            parseJSONDocument(jsonObject)
            return
        }
        for rawLine in lines {
            let indent = Self.leadingSpaceCount(in: rawLine)
            if var pending = pendingRule {
                // Release the stored value before appending, so a long
                // wrapped scalar does not copy its entire prefix per line.
                pendingRule = nil
                if rawLine.trimmingCharacters(in: .whitespaces).isEmpty {
                    pending.emptyLines += 1
                    pendingRule = pending
                    continue
                }
                if indent > pending.indent {
                    let continuation = Self.removingComment(
                        from: rawLine,
                        quote: &pending.quote
                    ).trimmingCharacters(in: .whitespaces)
                    guard !continuation.isEmpty else {
                        pendingRule = pending
                        continue
                    }
                    // YAML flow scalars fold adjacent content lines to a
                    // space; empty lines retain paragraph line feeds. Keep
                    // quote state so a quoted continuation can contain '#'.
                    pending.value += pending.emptyLines == 0
                        ? " " : String(repeating: "\n", count: pending.emptyLines)
                    pending.value += continuation
                    pending.emptyLines = 0
                    pendingRule = pending
                    continue
                }
                appendRule(pending.value)
            }
            let line = Self.removingComment(from: rawLine)
            guard !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }

            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if indent == 0,
               !trimmed.hasPrefix("-"),
               let (key, value) = Self.keyValue(in: trimmed) {
                finishPendingItem()
                finishPendingProvider()
                if key.lowercased() == "ipv6", let flag = Self.boolean(value) {
                    allowsIPv6 = flag
                }
                section = Section(rawValue: key.lowercased())
                itemIndent = nil
                itemFieldIndent = nil
                providerIndent = nil
                providerFieldIndent = nil
                readingMembers = false
                dnsFieldIndent = nil
                dnsNestedField = nil
                dnsFallbackFilterSubfield = nil
                if section == .dns {
                    dns.isPresent = true
                }
                if let section, !value.isEmpty {
                    parseInlineSection(section, value: value)
                }
                continue
            }

            switch section {
            case .dns:
                parseDNS(line: trimmed, indent: indent)
            case .proxies, .proxyGroups:
                parseListItem(line: trimmed, indent: indent)
            case .proxyProviders, .ruleProviders:
                parseProvider(line: trimmed, indent: indent)
            case .rules:
                parseRule(line: trimmed, indent: indent)
            case .hosts:
                parseHostsLine(line: trimmed, indent: indent)
            case nil:
                continue
            }
        }

        finishPendingRule()
        finishPendingItem()
        finishPendingProvider()
        resolveDeferredGroupFilters()
        resolveRuleProviderReferences()
    }

    private mutating func parseJSONDocument(_ object: [String: Any]) {
        if let value = Self.jsonScalar(object["ipv6"]) {
            allowsIPv6 = Self.boolean(value) ?? false
        }
        if let fields = object["dns"] as? [String: Any] {
            dns.isPresent = true
            for (key, value) in fields {
                // A policy may name one resolver or a list. Only transport
                // categories and entry counts survive this projection.
                if key == "nameserver-policy",
                   let policies = value as? [String: Any] {
                    dns.nameserverPolicyCount = policies.count
                    for (policyKey, resolvers) in policies {
                        recordDNSNameserverPolicyResourceRequirements(policyKey)
                        for resolver in Self.jsonStrings(resolvers) {
                            recordDNSTransport(resolver)
                        }
                    }
                } else if key == "fallback-filter",
                          let filter = value as? [String: Any] {
                    dns.hasFallbackFilter = !filter.isEmpty
                    if let geoipVal = Self.jsonScalar(filter["geoip"]),
                       Self.boolean(geoipVal) == true {
                        requiresCountryMMDB = true
                    }
                    if !Self.jsonStrings(filter["geosite"]).isEmpty {
                        requiresGeoSiteDatabase = true
                    }
                } else if !(value is NSNull),
                          let data = try? JSONSerialization.data(
                            withJSONObject: value,
                            options: [.fragmentsAllowed, .withoutEscapingSlashes]
                          ),
                          let field = String(data: data, encoding: .utf8) {
                    parseDNSRootField(key: key, value: field)
                }
            }
        }
        if let jsonHosts = object["hosts"] as? [String: Any] {
            for (host, target) in jsonHosts {
                if let targetStr = target as? String {
                    hosts[host] = targetStr
                }
            }
        }
        for destination in [Section.proxies, .proxyGroups] {
            section = destination
            for fields in object[destination.rawValue] as? [[String: Any]] ?? [] {
                item = Item(
                    name: Self.jsonString(fields["name"]),
                    type: Self.jsonString(fields["type"])
                )
                if destination == .proxies {
                    item?.server = Self.jsonString(fields["server"])
                    item?.port = Self.jsonPort(fields["port"])
                    let dialer = Self.jsonString(fields["dialer-proxy"]).isEmpty
                        ? Self.jsonString(fields["connect-via"])
                        : Self.jsonString(fields["dialer-proxy"])
                    if !dialer.isEmpty {
                        item?.dialerProxy = dialer
                    }
                    for key in Self.compatibilityKeys {
                        guard let value = fields[key] else { continue }
                        if let options = value as? [String: Any] {
                            let enabled = Self.jsonScalar(options["enabled"]).flatMap(Self.boolean)
                            recordCompatibilityField(key, value: enabled == false ? "false" : "true")
                        } else if let scalar = Self.jsonScalar(value) {
                            recordCompatibilityField(key, value: scalar)
                        }
                    }
                } else {
                    item?.members = Self.jsonStrings(fields["proxies"])
                        + Self.jsonStrings(fields["use"])
                    if let inc = Self.jsonScalar(fields["include-all"]).flatMap(Self.boolean), inc {
                        item?.includeAll = true
                    }
                    if let incProxies = Self.jsonScalar(fields["include-all-proxies"]).flatMap(Self.boolean), incProxies {
                        item?.includeAll = true
                    }
                    if let incProviders = Self.jsonScalar(fields["include-all-providers"]).flatMap(Self.boolean), incProviders {
                        item?.includeAll = true
                    }
                    let filterStr = Self.jsonString(fields["filter"])
                    if !filterStr.isEmpty {
                        item?.filterPattern = filterStr
                    }
                    let excludeStr = Self.jsonString(fields["exclude-filter"])
                    if !excludeStr.isEmpty {
                        item?.excludeFilterPattern = excludeStr
                    }
                    let strategyStr = Self.jsonString(fields["strategy"])
                    if !strategyStr.isEmpty {
                        item?.loadBalanceStrategy = strategyStr
                    }
                    if let intervalStr = Self.jsonScalar(fields["interval"]), let interval = Int(intervalStr) {
                        item?.intervalSeconds = interval
                    }
                    if let toleranceStr = Self.jsonScalar(fields["tolerance"]), let tolerance = Int(toleranceStr) {
                        item?.toleranceMilliseconds = tolerance
                    }
                }
                finishPendingItem()
            }
        }
        resolveDeferredGroupFilters()
        for destination in [Section.proxyProviders, .ruleProviders] {
            section = destination
            let fields = object[destination.rawValue] as? [String: Any] ?? [:]
            // JSON object member order is not semantic. Keep provider IDs
            // deterministic without changing ordered proxy/group/rule arrays.
            for name in fields.keys.sorted() {
                guard let values = fields[name] as? [String: Any] else { continue }
                var item = Item(
                    name: String(name.prefix(160)),
                    type: Self.jsonString(values["type"])
                )
                let behavior = Self.jsonString(values["behavior"]).lowercased()
                if !behavior.isEmpty { item.behavior = behavior }
                let format = Self.jsonString(values["format"]).lowercased()
                if !format.isEmpty { item.format = format }
                if let intervalStr = Self.jsonScalar(values["interval"]),
                   let interval = Int(intervalStr), interval > 0 {
                    item.intervalSeconds = interval
                }
                provider = item
                finishPendingProvider()
            }
        }
        for rule in object["rules"] as? [String] ?? [] {
            appendRule(rule)
        }
        resolveRuleProviderReferences()
        if let jsonHosts = object["hosts"] as? [String: Any] {
            for (key, val) in jsonHosts {
                let k = key.trimmingCharacters(in: .whitespaces).lowercased()
                if let stringVal = Self.jsonScalar(val)?.trimmingCharacters(in: .whitespaces), !stringVal.isEmpty {
                    hosts[k] = Self.scalar(stringVal)
                }
            }
        }
    }

    private static func jsonString(_ value: Any?) -> String {
        guard let string = value as? String else { return "" }
        return String(string.prefix(160))
    }

    private static func jsonStrings(_ value: Any?) -> [String] {
        let strings = value as? [String] ?? (value as? String).map { [$0] } ?? []
        return strings.filter { !$0.isEmpty }.map { String($0.prefix(160)) }
    }

    private static func jsonScalar(_ value: Any?) -> String? {
        guard let value, value is String || value is NSNumber,
              let data = try? JSONSerialization.data(
                withJSONObject: value,
                options: [.fragmentsAllowed, .withoutEscapingSlashes]
              ) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func jsonPort(_ value: Any?) -> String {
        if let string = value as? String { return scalar(string) }
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID(),
              !["f", "d"].contains(String(cString: number.objCType))
        else { return "" }
        // NSNumber.stringValue erases the decimal part of 443.0. Reject its
        // floating representation first, just as UInt16 does for YAML text.
        return number.stringValue
    }

    private var summary: ProfileConfigurationSummary {
        ProfileConfigurationSummary(
            dns: dns.summary,
            proxies: proxies,
            proxyGroups: groups,
            proxyProviders: proxyProviders,
            rules: rules,
            allRules: allRules,
            ruleProviders: ruleProviders,
            proxyCount: proxyCount,
            proxyGroupCount: proxyGroupCount,
            proxyProviderCount: proxyProviderCount,
            ruleCount: ruleCount,
            ruleProviderCount: ruleProviderCount,
            directRuleCount: directRuleCount,
            proxyRuleCount: proxyRuleCount,
            rejectRuleCount: rejectRuleCount,
            requiresCountryMMDB: requiresCountryMMDB,
            requiresGeoSiteDatabase: requiresGeoSiteDatabase,
            allowsIPv6: allowsIPv6,
            compatibility: compatibility.report,
            subscriptionNoticeNames: subscriptionNoticeNames
        )
    }

    private mutating func parseInlineSection(_ section: Section, value: String) {
        guard value != "[]", value != "{}" else { return }
        if section == .dns,
           value.hasPrefix("{"),
           value.hasSuffix("}") {
            for field in Self.splitTopLevel(
                String(value.dropFirst().dropLast()),
                separator: ","
            ) {
                guard let (key, fieldValue) = Self.keyValue(in: field) else {
                    continue
                }
                parseDNSRootField(key: key, value: fieldValue)
            }
        } else if section == .rules,
           value.hasPrefix("["),
           value.hasSuffix("]") {
            for scalar in Self.splitFlowSequence(value) {
                appendRule(scalar)
            }
        } else if section == .hosts,
           value.hasPrefix("{"),
           value.hasSuffix("}") {
            for field in Self.splitTopLevel(
                String(value.dropFirst().dropLast()),
                separator: ","
            ) {
                guard let (key, fieldValue) = Self.keyValue(in: field) else {
                    continue
                }
                let k = key.trimmingCharacters(in: .whitespaces).lowercased()
                let rawVal = Self.scalar(fieldValue).trimmingCharacters(in: .whitespaces)
                let v: String
                if rawVal.hasPrefix("["), rawVal.hasSuffix("]") {
                    v = Self.splitFlowSequence(rawVal).first ?? ""
                } else {
                    v = rawVal
                }
                if !k.isEmpty, !v.isEmpty {
                    hosts[k] = v
                }
            }
        }
    }

    private mutating func parseDNS(line: String, indent: Int) {
        if dnsFieldIndent == nil { dnsFieldIndent = indent }
        guard let rootIndent = dnsFieldIndent else { return }

        if indent == rootIndent,
           !line.hasPrefix("-"),
           let (key, value) = Self.keyValue(in: line) {
            dnsNestedField = value.isEmpty ? key.lowercased() : nil
            dnsFallbackFilterSubfield = nil
            parseDNSRootField(key: key, value: value)
            return
        }

        guard let nestedField = dnsNestedField else { return }
        // A YAML block sequence may align its '-' with the mapping key.
        // Sibling keys above already replace the pending field, so these
        // entries cannot leak into the preceding DNS list.
        if indent >= rootIndent, line.hasPrefix("-") {
            let value = String(line.dropFirst())
                .trimmingCharacters(in: .whitespaces)
            if nestedField == "fallback-filter", dnsFallbackFilterSubfield == "geosite" {
                if !Self.scalar(value).isEmpty {
                    requiresGeoSiteDatabase = true
                }
            } else {
                appendDNSListValue(value, field: nestedField)
            }
            return
        }
        guard indent > rootIndent else { return }
        guard let (subKey, value) = Self.keyValue(in: line) else { return }
        switch nestedField {
        case "nameserver-policy":
            dns.nameserverPolicyCount += 1
            recordDNSNameserverPolicyResourceRequirements(subKey)
            recordDNSTransports(value)
        case "listen":
            dns.hasListener = true
        case "fallback-filter":
            dns.hasFallbackFilter = true
            dnsFallbackFilterSubfield = Self.scalar(subKey).lowercased()
            recordDNSFallbackFilterResourceRequirements(key: subKey, value: value)
        case "edns-client-subnet":
            dns.hasEDNSClientSubnet = true
        default:
            break
        }
    }

    private mutating func parseDNSRootField(key: String, value: String) {
        let key = key.lowercased()
        switch key {
        case "enable":
            dns.isEnabled = Self.boolean(value) ?? dns.isEnabled
        case "ipv6":
            if let flag = Self.boolean(value) {
                dns.allowsIPv6 = flag
                dns.hasExplicitIPv6 = true
            }
        case "use-hosts":
            dns.usesHosts = Self.boolean(value) ?? dns.usesHosts
        case "respect-rules":
            dns.respectsRules = Self.boolean(value) ?? dns.respectsRules
        case "enhanced-mode":
            dns.mode = switch Self.scalar(value).lowercased() {
            case "normal": .normal
            case "fake-ip", "fakeip": .fakeIP
            case "redir-host", "redirhost": .redirHost
            default: .unsupported
            }
        case "fake-ip-range":
            dns.hasExplicitFakeIPRange = !Self.scalar(value).isEmpty
        case "listen":
            dns.hasListener = !value.isEmpty && value != "{}"
        case "fallback-filter":
            dns.hasFallbackFilter = !value.isEmpty && value != "{}"
            if value.hasPrefix("{"), value.hasSuffix("}") {
                for item in Self.splitTopLevel(
                    String(value.dropFirst().dropLast()),
                    separator: ","
                ) {
                    guard let (subKey, subVal) = Self.keyValue(in: item) else { continue }
                    recordDNSFallbackFilterResourceRequirements(key: subKey, value: subVal)
                }
            }
        case "edns-client-subnet":
            dns.hasEDNSClientSubnet = !value.isEmpty && value != "{}"
        case "nameserver", "fallback", "default-nameserver",
             "proxy-server-nameserver", "fake-ip-filter":
            guard !value.isEmpty else { return }
            for item in Self.splitFlowSequence(value) {
                appendDNSListValue(item, field: key)
            }
        case "nameserver-policy":
            guard value.hasPrefix("{"), value.hasSuffix("}") else { return }
            for item in Self.splitTopLevel(
                String(value.dropFirst().dropLast()),
                separator: ","
            ) {
                guard let (policyKey, server) = Self.keyValue(in: item) else { continue }
                dns.nameserverPolicyCount += 1
                recordDNSNameserverPolicyResourceRequirements(policyKey)
                recordDNSTransports(server)
            }
        default:
            break
        }
    }

    private mutating func appendDNSListValue(_ value: String, field: String) {
        guard !Self.scalar(value).isEmpty else { return }
        switch field {
        case "nameserver":
            dns.nameserverCount += 1
            recordDNSTransport(value)
        case "fallback":
            dns.fallbackCount += 1
            recordDNSTransport(value)
        case "default-nameserver":
            dns.defaultNameserverCount += 1
            recordDNSTransport(value)
        case "proxy-server-nameserver":
            dns.proxyNameserverCount += 1
            recordDNSTransport(value)
        case "nameserver-policy":
            recordDNSTransports(value)
        case "fake-ip-filter":
            dns.fakeIPFilterCount += 1
        default:
            break
        }
    }

    private mutating func recordDNSTransports(_ rawValue: String) {
        let trimmed = rawValue.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("["), trimmed.hasSuffix("]") {
            for entry in Self.splitFlowSequence(trimmed) {
                recordDNSTransport(entry)
            }
        } else {
            recordDNSTransport(rawValue)
        }
    }

    private mutating func recordDNSTransport(_ rawValue: String) {
        let value = Self.scalar(rawValue).lowercased()
        guard !value.isEmpty else { return }
        let transport: DNSUpstreamTransport
        if !value.contains("://") {
            transport = .udp
        } else if value.hasPrefix("udp://") {
            transport = .udp
        } else if value.hasPrefix("tcp://") {
            transport = .tcp
        } else if value.hasPrefix("tls://") || value.hasPrefix("quic://") {
            transport = .dnsOverTLS
        } else if value.hasPrefix("https://") || value.hasPrefix("h3://") {
            transport = .dnsOverHTTPS
        } else if value.hasPrefix("dhcp://") {
            transport = .dhcp
        } else {
            transport = .unsupported
        }
        dns.upstreamTransports.insert(transport)
    }

    private mutating func parseListItem(line: String, indent: Int) {
        guard let section else { return }

        if line.hasPrefix("-") {
            if itemIndent == nil { itemIndent = indent }
            if indent == itemIndent {
                finishPendingItem()
                item = Item()
                itemFieldIndent = nil
                readingMembers = false
                parseItemFields(String(line.dropFirst()).trimmingCharacters(in: .whitespaces))
                return
            }

            if section == .proxyGroups, readingMembers, indent > (itemIndent ?? 0) {
                let member = Self.scalar(
                    String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
                )
                if !member.isEmpty { item?.members.append(member) }
            }
            return
        }

        guard item != nil, indent > (itemIndent ?? -1),
              let (key, value) = Self.keyValue(in: line)
        else { return }
        if itemFieldIndent == nil { itemFieldIndent = indent }
        guard indent == itemFieldIndent else { return }
        switch key.lowercased() {
        case "name":
            item?.name = Self.scalar(value)
            readingMembers = false
        case "type":
            item?.type = Self.scalar(value)
            readingMembers = false
        case "server" where section == .proxies:
            item?.server = Self.scalar(value)
            readingMembers = false
        case "port" where section == .proxies:
            item?.port = Self.scalar(value)
            readingMembers = false
        case let key where section == .proxies && (key == "dialer-proxy" || key == "connect-via"):
            let dialer = Self.scalar(value)
            if !dialer.isEmpty { item?.dialerProxy = dialer }
            readingMembers = false
        case let key where section == .proxies && Self.compatibilityKeys.contains(key):
            recordCompatibilityField(key, value: value)
            readingMembers = false
        case let key where section == .proxyGroups
            && (key == "proxies" || key == "use"):
            readingMembers = value.isEmpty
            if !value.isEmpty {
                item?.members.append(contentsOf: Self.splitFlowSequence(value))
            }
        case let key where section == .proxyGroups
            && (key == "include-all" || key == "include-all-proxies" || key == "include-all-providers"):
            readingMembers = false
            if Self.boolean(value) == true {
                item?.includeAll = true
            }
        case "filter" where section == .proxyGroups:
            readingMembers = false
            let pattern = Self.regexScalar(value)
            if !pattern.isEmpty {
                item?.filterPattern = pattern
            }
        case "exclude-filter" where section == .proxyGroups:
            readingMembers = false
            let pattern = Self.regexScalar(value)
            if !pattern.isEmpty {
                item?.excludeFilterPattern = pattern
            }
        default:
            readingMembers = false
        }
    }

    private mutating func parseItemFields(_ value: String) {
        guard !value.isEmpty else { return }
        let fields = value.hasPrefix("{") && value.hasSuffix("}")
            ? Self.splitTopLevel(String(value.dropFirst().dropLast()), separator: ",")
            : [value]
        for field in fields {
            guard let (key, value) = Self.keyValue(in: field) else { continue }
            switch key.lowercased() {
            case "name": item?.name = Self.scalar(value)
            case "type": item?.type = Self.scalar(value)
            case "server" where section == .proxies:
                item?.server = Self.scalar(value)
            case "port" where section == .proxies:
                item?.port = Self.scalar(value)
            case let key where section == .proxies && (key == "dialer-proxy" || key == "connect-via"):
                let dialer = Self.scalar(value)
                if !dialer.isEmpty { item?.dialerProxy = dialer }
            case let key where section == .proxies && Self.compatibilityKeys.contains(key):
                recordCompatibilityField(key, value: value)
            case let key where section == .proxyGroups
                && (key == "proxies" || key == "use"):
                item?.members.append(contentsOf: Self.splitFlowSequence(value))
            case let key where section == .proxyGroups
                && (key == "include-all" || key == "include-all-proxies" || key == "include-all-providers"):
                if Self.boolean(value) == true {
                    item?.includeAll = true
                }
            case "filter" where section == .proxyGroups:
                let pattern = Self.regexScalar(value)
                if !pattern.isEmpty {
                    item?.filterPattern = pattern
                }
            case "exclude-filter" where section == .proxyGroups:
                let pattern = Self.regexScalar(value)
                if !pattern.isEmpty {
                    item?.excludeFilterPattern = pattern
                }
            case "strategy" where section == .proxyGroups:
                let strategy = Self.scalar(value)
                if !strategy.isEmpty {
                    item?.loadBalanceStrategy = strategy
                }
            case "interval" where section == .proxyGroups:
                item?.intervalSeconds = Int(Self.scalar(value))
            case "tolerance" where section == .proxyGroups:
                item?.toleranceMilliseconds = Int(Self.scalar(value))
            default: continue
            }
        }
    }

    private mutating func finishPendingItem() {
        guard let item, let section else {
            self.item = nil
            return
        }
        defer { self.item = nil }

        switch section {
        case .proxies:
            if !item.name.isEmpty, SubscriptionNoticeClassifier.isNotice(item.name) {
                if subscriptionNoticeNames.count < SubscriptionNoticeClassifier.maximumNotices {
                    subscriptionNoticeNames.append(item.name)
                }
            } else {
                proxyCount += 1
                if !item.name.isEmpty {
                    allProxyNames.append(item.name)
                }
            }
            let recognition = Self.recognition(of: item)
            compatibility.record(item: item, recognition: recognition)
            if !item.server.isEmpty,
               let port = UInt16(item.port),
               port > 0 {
                let endpoint = ProfileUpstreamEndpoint(host: item.server, port: port)
                if upstreamEndpoints.count < ProfileUpstreamEndpointInspector.maximumEndpoints {
                    upstreamEndpoints.append(endpoint)
                }
                if !item.name.isEmpty, namedEndpoints.count < ProfileUpstreamEndpointInspector.maximumEndpoints {
                    namedEndpoints[item.name] = endpoint
                }
            }
            guard proxies.count < ProfileConfigurationInspector.maximumDisplayedItemsPerSection else {
                return
            }
            let name = item.name.isEmpty ? "Unnamed proxy" : item.name
            let type = item.type.isEmpty ? "Unknown" : item.type
            let explicitTransport: String?
            if !item.network.isEmpty {
                explicitTransport = item.network
            } else if !item.plugin.isEmpty {
                explicitTransport = item.plugin
            } else {
                explicitTransport = nil
            }
            proxies.append(
                ProxyConfigurationSummary(
                    id: proxies.count,
                    name: name,
                    protocolName: type,
                    transportName: explicitTransport,
                    dialerProxy: item.dialerProxy,
                    recognition: recognition
                )
            )
        case .proxyGroups:
            proxyGroupCount += 1
            guard groups.count < ProfileConfigurationInspector.maximumDisplayedItemsPerSection else {
                return
            }
            let groupIndex = groups.count
            if item.includeAll || item.filterPattern != nil || item.excludeFilterPattern != nil {
                deferredGroupFilters.append(
                    GroupFilterSpec(
                        groupIndex: groupIndex,
                        includeAll: item.includeAll,
                        filterPattern: item.filterPattern,
                        excludeFilterPattern: item.excludeFilterPattern,
                        explicitMembers: item.members
                    )
                )
            }
            groups.append(
                ProxyGroupConfigurationSummary(
                    id: groupIndex,
                    name: item.name.isEmpty ? "Unnamed group" : item.name,
                    strategy: item.type.isEmpty ? "Unknown" : item.type,
                    memberCount: item.members.count,
                    members: Array(
                        item.members.prefix(
                            ProfileConfigurationInspector
                                .maximumDisplayedItemsPerSection
                        )
                    ),
                    loadBalanceStrategy: item.loadBalanceStrategy,
                    intervalSeconds: item.intervalSeconds,
                    toleranceMilliseconds: item.toleranceMilliseconds
                )
            )
        default:
            break
        }
    }

    private mutating func resolveDeferredGroupFilters() {
        guard !deferredGroupFilters.isEmpty else { return }
        for spec in deferredGroupFilters {
            guard spec.groupIndex < groups.count else { continue }
            var candidates: [String] = spec.explicitMembers
            if spec.includeAll || candidates.isEmpty {
                for proxyName in allProxyNames where !candidates.contains(proxyName) {
                    candidates.append(proxyName)
                }
            }
            if let pattern = spec.filterPattern {
                if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                    let explicitSet = Set(spec.explicitMembers)
                    candidates = candidates.filter { name in
                        if explicitSet.contains(name) && spec.includeAll {
                            return true
                        }
                        let range = NSRange(name.startIndex..<name.endIndex, in: name)
                        return regex.firstMatch(in: name, options: [], range: range) != nil
                    }
                } else {
                    compatibility.count(option: "group-filter-regex")
                }
            }
            if let excludePattern = spec.excludeFilterPattern {
                if let excludeRegex = try? NSRegularExpression(pattern: excludePattern, options: []) {
                    let explicitSet = Set(spec.explicitMembers)
                    candidates = candidates.filter { name in
                        if explicitSet.contains(name) && spec.includeAll {
                            return true
                        }
                        let range = NSRange(name.startIndex..<name.endIndex, in: name)
                        return excludeRegex.firstMatch(in: name, options: [], range: range) == nil
                    }
                } else {
                    compatibility.count(option: "group-filter-regex")
                }
            }
            let existing = groups[spec.groupIndex]
            groups[spec.groupIndex] = ProxyGroupConfigurationSummary(
                id: existing.id,
                name: existing.name,
                strategy: existing.strategy,
                memberCount: candidates.count,
                members: Array(
                    candidates.prefix(
                        ProfileConfigurationInspector.maximumDisplayedItemsPerSection
                    )
                ),
                loadBalanceStrategy: existing.loadBalanceStrategy,
                intervalSeconds: existing.intervalSeconds,
                toleranceMilliseconds: existing.toleranceMilliseconds
            )
        }
        deferredGroupFilters.removeAll()
    }

    private mutating func parseProvider(line: String, indent: Int) {
        guard !line.hasPrefix("-"), let (key, value) = Self.keyValue(in: line) else {
            return
        }
        if providerIndent == nil { providerIndent = indent }
        if indent == providerIndent {
            finishPendingProvider()
            provider = Item(name: Self.scalar(key))
            providerFieldIndent = nil
            if value.hasPrefix("{") && value.hasSuffix("}") {
                for field in Self.splitTopLevel(
                    String(value.dropFirst().dropLast()),
                    separator: ","
                ) {
                    if let (fieldKey, fieldValue) = Self.keyValue(in: field) {
                        applyProviderField(key: fieldKey, value: fieldValue)
                    }
                }
            }
        } else if indent > (providerIndent ?? -1) {
            if providerFieldIndent == nil { providerFieldIndent = indent }
            if indent == providerFieldIndent {
                applyProviderField(key: key, value: value)
            }
        }
    }

    private mutating func applyProviderField(key: String, value: String) {
        let scalarValue = Self.scalar(value)
        switch key.lowercased() {
        case "type":
            provider?.type = scalarValue
        case "behavior":
            if !scalarValue.isEmpty {
                provider?.behavior = scalarValue.lowercased()
            }
        case "format":
            if !scalarValue.isEmpty {
                provider?.format = scalarValue.lowercased()
            }
        case "interval":
            if let seconds = Int(scalarValue), seconds > 0 {
                provider?.intervalSeconds = seconds
            }
        default:
            break
        }
    }

    private mutating func finishPendingProvider() {
        guard let provider, let section else {
            self.provider = nil
            return
        }
        defer { self.provider = nil }

        let destination: WritableKeyPath<Parser, [ProviderConfigurationSummary]>
        switch section {
        case .proxyProviders:
            proxyProviderCount += 1
            destination = \.proxyProviders
        case .ruleProviders:
            ruleProviderCount += 1
            destination = \.ruleProviders
        default: return
        }
        guard self[keyPath: destination].count
                < ProfileConfigurationInspector.maximumDisplayedItemsPerSection
        else { return }
        let index = self[keyPath: destination].count
        self[keyPath: destination].append(
            ProviderConfigurationSummary(
                id: index,
                name: provider.name.isEmpty ? "Unnamed provider" : provider.name,
                sourceType: provider.type.isEmpty ? "Unknown" : provider.type,
                behavior: provider.behavior,
                format: provider.format,
                intervalSeconds: provider.intervalSeconds
            )
        )
    }

    private mutating func resolveRuleProviderReferences() {
        guard !ruleSetReferences.isEmpty, !ruleProviders.isEmpty else { return }
        for index in ruleProviders.indices {
            let existing = ruleProviders[index]
            let key = existing.name.lowercased()
            guard let ref = ruleSetReferences[key] else { continue }
            ruleProviders[index] = ProviderConfigurationSummary(
                id: existing.id,
                name: existing.name,
                sourceType: existing.sourceType,
                behavior: existing.behavior,
                format: existing.format,
                intervalSeconds: existing.intervalSeconds,
                referencedRuleCount: ref.count,
                referencedTargets: ref.targets
            )
        }
    }

    private mutating func parseRule(line: String, indent: Int) {
        guard line.hasPrefix("-") else { return }
        var quote: Character?
        let value = Self.removingComment(
            from: String(line.dropFirst()), quote: &quote
        ).trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return }
        pendingRule = PendingRule(indent: indent, value: value, quote: quote)
    }

    private mutating func finishPendingRule() {
        guard let pending = pendingRule else { return }
        pendingRule = nil
        appendRule(pending.value)
    }

    private mutating func parseHostsLine(line: String, indent: Int) {
        guard !line.hasPrefix("-"), let (key, rawTarget) = Self.keyValue(in: line) else { return }
        let k = key.trimmingCharacters(in: .whitespaces).lowercased()
        let rawVal = Self.scalar(rawTarget).trimmingCharacters(in: .whitespaces)
        let v: String
        if rawVal.hasPrefix("["), rawVal.hasSuffix("]") {
            v = Self.splitFlowSequence(rawVal).first ?? ""
        } else {
            v = rawVal
        }
        guard !k.isEmpty, !v.isEmpty else { return }
        hosts[k] = v
    }

    /// "Claude" for `com.anthropic.claudefordesktop;/Applications/Claude.app`.
    static func applicationName(_ payload: String) -> String {
        guard let separator = payload.firstIndex(of: ";") else { return payload }
        let identifier = String(payload[..<separator])
        let path = String(payload[payload.index(after: separator)...])
            .removingPercentEncoding ?? ""
        if !path.isEmpty {
            let name = (path as NSString).lastPathComponent
            return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
        }
        return identifier.isEmpty ? payload : identifier
    }

    private mutating func appendRule(_ rawValue: String) {
        let value = Self.scalar(rawValue)
        let fields = Self.splitTopLevel(value, separator: ",").map(Self.scalar)
        guard let kind = fields.first, !kind.isEmpty else { return }
        recordResourceRequirements(kind: kind, rawValue: rawValue)
        ruleCount += 1
        compatibility.record(ruleKind: kind)
        var optionCount = 0
        while fields.count - optionCount > 2 {
            let candidate = fields[fields.count - 1 - optionCount].lowercased()
            if candidate == "no-resolve" || candidate == "src" {
                optionCount += 1
            } else {
                break
            }
        }
        let hasNoResolve = fields.dropFirst(max(2, fields.count - optionCount)).contains {
            $0.lowercased() == "no-resolve"
        }
        let targetIndex = fields.count > 1
            ? fields.count - 1 - optionCount
            : nil
        let target = targetIndex.map { fields[$0] } ?? "Unknown"
        switch target.uppercased() {
        case "DIRECT":
            directRuleCount += 1
        case "REJECT", "REJECT-DROP":
            rejectRuleCount += 1
        default:
            proxyRuleCount += 1
        }
        guard allRules.count < ProfileConfigurationInspector.maximumEvaluatedRules else {
            return
        }
        let criteriaFields = targetIndex.map { fields[1..<$0] } ?? []
        let criteria = criteriaFields.isEmpty ? nil : criteriaFields.joined(separator: ", ")
        if kind.uppercased() == "RULE-SET",
           let setKey = criteria?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !setKey.isEmpty {
            var entry = ruleSetReferences[setKey] ?? (0, [])
            entry.count += 1
            if !entry.targets.contains(target) {
                entry.targets.append(target)
            }
            ruleSetReferences[setKey] = entry
        }
        let order = allRules.count + 1
        let compactValue = value.filter { !$0.isWhitespace }.uppercased()
        let synthesizedKey = [kind, criteria ?? "", target].filter { !$0.isEmpty }.joined(separator: ",").filter { !$0.isWhitespace }.uppercased()
        let isCustom = customRuleSignatures.contains(compactValue) || customRuleSignatures.contains(synthesizedKey)
        let ruleSummary = RuleConfigurationSummary(
            id: allRules.count,
            order: order,
            kind: kind,
            criteria: kind.uppercased() == "AETHER-APP"
                ? criteria.map(Self.applicationName) : criteria,
            target: target,
            isCustom: isCustom,
            noResolve: hasNoResolve
        )
        allRules.append(ruleSummary)
        if rules.count < ProfileConfigurationInspector.maximumDisplayedItemsPerSection {
            rules.append(ruleSummary)
        }
    }

    private mutating func recordResourceRequirements(
        kind: String,
        rawValue: String
    ) {
        let normalizedKind = kind
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        let compactRule = rawValue
            .filter { !$0.isWhitespace }
            .uppercased()
        if normalizedKind == "GEOIP" || normalizedKind == "SRC-GEOIP"
            || compactRule.contains("(GEOIP,") || compactRule.contains("(SRC-GEOIP,") {
            requiresCountryMMDB = true
        }
        if normalizedKind == "GEOSITE" || compactRule.contains("(GEOSITE,") {
            requiresGeoSiteDatabase = true
        }
    }

    private mutating func recordDNSNameserverPolicyResourceRequirements(
        _ rawKey: String
    ) {
        let unquoted = Self.unquoted(rawKey)
        for token in unquoted.split(separator: ",") {
            let candidate = Self.unquoted(String(token))
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if candidate.hasPrefix("geosite:") {
                requiresGeoSiteDatabase = true
                return
            }
        }
    }

    private mutating func recordDNSFallbackFilterResourceRequirements(
        key: String,
        value: String
    ) {
        let normalizedKey = Self.scalar(key).lowercased()
        switch normalizedKey {
        case "geoip":
            if Self.boolean(value) == true {
                requiresCountryMMDB = true
            }
        case "geosite":
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != "[]" else { return }
            if trimmed.hasPrefix("["), trimmed.hasSuffix("]") {
                let entries = Self.splitFlowSequence(trimmed)
                    .map { Self.scalar($0) }
                    .filter { !$0.isEmpty }
                if !entries.isEmpty {
                    requiresGeoSiteDatabase = true
                }
            } else if !Self.scalar(trimmed).isEmpty {
                requiresGeoSiteDatabase = true
            }
        default:
            break
        }
    }

    /// Node keys that decide whether the engine can use a node.
    static let compatibilityKeys: Set<String> = [
        "network", "plugin", "encryption",
    ]

    private mutating func recordCompatibilityField(_ key: String, value: String) {
        let scalar = Self.scalar(value)
        switch key {
        case "network": item?.network = scalar.lowercased()
        case "plugin": item?.plugin = scalar.lowercased()
        case "encryption": item?.encryption = Self.unquoted(value)
        default: break
        }
    }

    /// The type names match the engine exactly: it has no aliases such as
    /// `hy2` or `shadowsocks` for `type`.
    private static func recognition(of item: Item) -> ProxyConfigurationSummary.Recognition {
        guard !item.name.isEmpty, !item.type.isEmpty else { return .incomplete }
        let type = item.type.lowercased()
        guard EngineCapabilities.outboundTypes.contains(type) else {
            return .unsupported(.protocolType(type))
        }
        if let networks = EngineCapabilities.networks[type],
           !item.network.isEmpty,
           !networks.contains(item.network) {
            return .unsupported(.network(item.network))
        }
        if type == "ss", !item.plugin.isEmpty,
           !EngineCapabilities.shadowsocksPlugins.contains(item.plugin) {
            return .unsupported(.plugin(item.plugin))
        }
        if type == "vless", !Self.isSupportedVlessEncryption(item.encryption) {
            return .unsupported(.option("encryption"))
        }
        return .recognized
    }

    private static func isSupportedVlessEncryption(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.lowercased() == "none" {
            return true
        }
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 4,
              parts[0] == "mlkem768x25519plus",
              ["native", "xorpub", "random"].contains(parts[1]),
              ["1rtt", "0rtt"].contains(parts[2])
        else {
            return false
        }
        var keyTokens: [String] = []
        var paddingIndex = 0
        var maxPaddingLen = 0
        for token in parts.dropFirst(3) {
            let dashParts = token.split(separator: "-", omittingEmptySubsequences: false)
            if keyTokens.isEmpty,
               dashParts.count == 3,
               let prob = Int(dashParts[0]),
               let minVal = Int(dashParts[1]),
               let maxVal = Int(dashParts[2]),
               prob >= 0, minVal >= 0, maxVal >= minVal
            {
                if paddingIndex == 0 && (prob < 100 || minVal < 35 || maxVal < 35) {
                    return false
                }
                if paddingIndex.isMultiple(of: 2) {
                    maxPaddingLen += max(minVal, maxVal)
                }
                paddingIndex += 1
                continue
            }
            keyTokens.append(token)
        }
        guard !keyTokens.isEmpty, maxPaddingLen <= 18 + 65535 else {
            return false
        }
        for token in keyTokens {
            guard let decoded = decodeBase64URL(token),
                  decoded.count == 32 || decoded.count == 1184
            else {
                return false
            }
        }
        return true
    }

    private static func decodeBase64URL(_ value: String) -> Data? {
        guard !value.isEmpty, !value.contains("="),
              !value.contains("+"), !value.contains("/")
        else {
            return nil
        }
        var base64 = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder == 1 {
            return nil
        } else if remainder > 1 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: base64)
    }

    private static func leadingSpaceCount(in line: String) -> Int {
        line.prefix(while: { $0 == " " }).count
    }

    private static func keyValue(in value: String) -> (String, String)? {
        let characters = Array(value)
        var quote: Character?
        var escaped = false
        var squareDepth = 0
        var braceDepth = 0
        for index in characters.indices {
            let character = characters[index]
            if escaped {
                escaped = false
                continue
            }
            if character == "\\", quote == "\"" {
                escaped = true
                continue
            }
            if let activeQuote = quote {
                if character == activeQuote { quote = nil }
                continue
            }
            if character == "\"" || character == "'" {
                quote = character
                continue
            }
            if character == "[" { squareDepth += 1 }
            if character == "]" { squareDepth = max(0, squareDepth - 1) }
            if character == "{" { braceDepth += 1 }
            if character == "}" { braceDepth = max(0, braceDepth - 1) }
            if character == ":", squareDepth == 0, braceDepth == 0 {
                let key = String(characters[..<index])
                    .trimmingCharacters(in: .whitespaces)
                let next = characters.index(after: index)
                let content = String(characters[next...])
                    .trimmingCharacters(in: .whitespaces)
                guard !key.isEmpty else { return nil }
                return (scalar(key), content)
            }
        }
        return nil
    }

    private static func splitFlowSequence(_ value: String) -> [String] {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else {
            let scalar = scalar(trimmed)
            return scalar.isEmpty ? [] : [scalar]
        }
        return splitTopLevel(String(trimmed.dropFirst().dropLast()), separator: ",")
            .map(scalar)
            .filter { !$0.isEmpty }
    }

    private static func splitTopLevel(_ value: String, separator: Character) -> [String] {
        let characters = Array(value)
        var values: [String] = []
        var start = characters.startIndex
        var quote: Character?
        var escaped = false
        var squareDepth = 0
        var braceDepth = 0

        for index in characters.indices {
            let character = characters[index]
            if escaped {
                escaped = false
                continue
            }
            if character == "\\", quote == "\"" {
                escaped = true
                continue
            }
            if let activeQuote = quote {
                if character == activeQuote { quote = nil }
                continue
            }
            if character == "\"" || character == "'" {
                quote = character
                continue
            }
            if character == "[" { squareDepth += 1 }
            if character == "]" { squareDepth = max(0, squareDepth - 1) }
            if character == "{" { braceDepth += 1 }
            if character == "}" { braceDepth = max(0, braceDepth - 1) }
            if character == separator, squareDepth == 0, braceDepth == 0 {
                values.append(String(characters[start..<index]))
                start = characters.index(after: index)
            }
        }
        values.append(String(characters[start...]))
        return values
    }

    private static func unquoted(_ value: String) -> String {
        var value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.count >= 2,
           (value.first == "\"" && value.last == "\"")
            || (value.first == "'" && value.last == "'") {
            value.removeFirst()
            value.removeLast()
        }
        return value
    }

    private static func scalar(_ value: String) -> String {
        String(unquoted(value).prefix(160))
    }

    private static func regexScalar(_ value: String) -> String {
        String(unquoted(value).prefix(2_048))
    }

    private static func boolean(_ value: String) -> Bool? {
        switch scalar(value).lowercased() {
        case "true": true
        case "false": false
        default: nil
        }
    }

    private static func removingComment(from line: String) -> String {
        var quote: Character?
        return removingComment(from: line, quote: &quote)
    }

    private static func removingComment(
        from line: String,
        quote: inout Character?
    ) -> String {
        let characters = Array(line)
        var escaped = false
        for index in characters.indices {
            let character = characters[index]
            if escaped {
                escaped = false
                continue
            }
            if character == "\\", quote == "\"" {
                escaped = true
                continue
            }
            if let activeQuote = quote {
                if character == activeQuote { quote = nil }
                continue
            }
            if character == "\"" || character == "'" {
                quote = character
                continue
            }
            if character == "#" {
                return String(characters[..<index])
            }
        }
        return line
    }
}

// MARK: - Subscription notices

/// Recognizes provider notices written as proxy entries (remaining traffic,
/// expiry, reset date, contact). Lives beside the summary parser so every
/// tool that compiles the parser on its own also gets the same rule.
public enum SubscriptionNoticeClassifier {
    /// Upper bound on notice names kept per profile; providers write a few.
    public static let maximumNotices = 32

    static let markers = [
        "剩余流量", "流量剩余", "套餐到期", "到期时间", "过期时间",
        "有效期", "官网地址", "官方网站", "客服邮箱", "联系邮箱",
        "距离下次重置", "下次重置", "重置剩余", "流量重置", "长期有效",
        "remaining traffic", "traffic remaining", "expires at",
        "expiration date", "subscription expires", "official website",
        "support email",
    ]

    private static let labelPattern =
        #"^(traffic|expire|expires|expiry|expiration|remaining|reset|website)\s*[:：]"#
    private static let emailPattern = #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#

    public static func isNotice(_ name: String) -> Bool {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !normalized.isEmpty else { return true }
        if markers.contains(where: normalized.contains) {
            return true
        }
        if normalized.range(of: labelPattern, options: .regularExpression) != nil {
            return true
        }
        // Only a whole email-like label is a notice. Node names that merely
        // contain an @ character remain nodes.
        return isEmail(normalized)
    }

    static func isEmail(_ value: String) -> Bool {
        value.range(of: emailPattern, options: .regularExpression) != nil
    }
}

/// What a subscription's notice entries say, read from their names. Used as
/// the fallback when the provider sends no `subscription-userinfo` header.
public struct SubscriptionNoticeSummary: Equatable, Sendable {
    public let noticeNames: [String]
    /// The remaining traffic as written, e.g. `154.92 GB`.
    public let remainingTraffic: String?
    public let remainingBytes: UInt64?
    /// The expiry as written: a normalized `yyyy-MM-dd` date, or the
    /// provider's own words for a plan that does not expire.
    public let expiry: String?
    /// The last second of the expiry day in the current calendar.
    public let expiresAt: Date?
    public let isLongTerm: Bool
    public let contacts: [String]

    public init(
        noticeNames: [String],
        remainingTraffic: String? = nil,
        remainingBytes: UInt64? = nil,
        expiry: String? = nil,
        expiresAt: Date? = nil,
        isLongTerm: Bool = false,
        contacts: [String] = []
    ) {
        self.noticeNames = noticeNames
        self.remainingTraffic = remainingTraffic
        self.remainingBytes = remainingBytes
        self.expiry = expiry
        self.expiresAt = expiresAt
        self.isLongTerm = isLongTerm
        self.contacts = contacts
    }

    private static let trafficMarkers = ["剩余流量", "流量剩余", "流量", "remaining", "traffic"]
    private static let expiryMarkers = ["到期", "过期", "有效期", "expire", "expiry", "expiration"]
    private static let longTermMarkers = ["长期有效", "永久", "无限期", "不限时", "never", "lifetime", "unlimited"]
    private static let contactMarkers = ["官网", "官方网站", "网址", "客服", "联系", "website", "support"]
    private static let amountPattern =
        #"([0-9]+(?:\.[0-9]+)?)\s*(TIB|TB|GIB|GB|MIB|MB|KIB|KB|T|G|M|K|B)(?![A-Z])"#
    private static let datePattern =
        #"([0-9]{4})\s*[-/.年]\s*([0-9]{1,2})\s*[-/.月]\s*([0-9]{1,2})"#

    /// Reads the notices among `names` (a group's members or the profile's
    /// proxies). Nil when none of them is a notice.
    public static func extract(
        from names: [String],
        calendar: Calendar = .current
    ) -> SubscriptionNoticeSummary? {
        var notices: [String] = []
        var seen = Set<String>()
        for name in names where SubscriptionNoticeClassifier.isNotice(name)
            && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && seen.insert(name).inserted {
            notices.append(name)
            if notices.count == SubscriptionNoticeClassifier.maximumNotices { break }
        }
        guard !notices.isEmpty else { return nil }

        var remainingTraffic: String?
        var remainingBytes: UInt64?
        var expiry: String?
        var expiresAt: Date?
        var isLongTerm = false
        var contacts: [String] = []

        for name in notices {
            let lower = name.lowercased()
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if SubscriptionNoticeClassifier.isEmail(lower)
                || contactMarkers.contains(where: lower.contains) {
                contacts.append(trimmed)
                continue
            }
            if expiry == nil, expiryMarkers.contains(where: lower.contains) {
                if longTermMarkers.contains(where: lower.contains) {
                    isLongTerm = true
                    expiry = value(afterLabelIn: trimmed)
                } else if let date = date(in: trimmed, calendar: calendar) {
                    expiry = date.text
                    expiresAt = date.end
                }
                if expiry != nil { continue }
            }
            if remainingTraffic == nil,
               trafficMarkers.contains(where: lower.contains),
               let amount = remaining(in: trimmed) {
                remainingTraffic = amount.text
                remainingBytes = amount.bytes
            }
        }
        return SubscriptionNoticeSummary(
            noticeNames: notices,
            remainingTraffic: remainingTraffic,
            remainingBytes: remainingBytes,
            expiry: expiry,
            expiresAt: expiresAt,
            isLongTerm: isLongTerm,
            contacts: contacts
        )
    }

    private static func value(afterLabelIn name: String) -> String {
        guard let colon = name.firstIndex(where: { $0 == ":" || $0 == "：" }) else {
            return name
        }
        let rest = name[name.index(after: colon)...]
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return rest.isEmpty ? name : rest
    }

    private static func amounts(in name: String) -> [(text: String, bytes: UInt64)] {
        guard let regex = try? NSRegularExpression(
            pattern: amountPattern,
            options: [.caseInsensitive]
        ) else { return [] }
        let range = NSRange(name.startIndex..., in: name)
        return regex.matches(in: name, range: range).compactMap { match in
            guard let numberRange = Range(match.range(at: 1), in: name),
                  let unitRange = Range(match.range(at: 2), in: name),
                  let number = Double(name[numberRange]), number.isFinite, number >= 0
            else { return nil }
            let unit = String(name[unitRange])
            let multiplier: Double = switch unit.uppercased().prefix(1) {
            case "T": 1_099_511_627_776
            case "G": 1_073_741_824
            case "M": 1_048_576
            case "K": 1_024
            default: 1
            }
            let bytes = number * multiplier
            guard bytes < Double(UInt64.max) else { return nil }
            return ("\(name[numberRange]) \(unit)", UInt64(bytes))
        }
    }

    /// `剩余流量：154.92 GB` names what is left; `Traffic: 20 GB / 200 GB`
    /// names used over total.
    private static func remaining(in name: String) -> (text: String, bytes: UInt64)? {
        let found = amounts(in: name)
        guard let first = found.first else { return nil }
        if found.count >= 2, name.contains("/") {
            let total = found[1]
            let left = total.bytes >= first.bytes ? total.bytes - first.bytes : 0
            return (formatBytes(left), left)
        }
        return first
    }

    private static func formatBytes(_ bytes: UInt64) -> String {
        let units: [(String, Double)] = [("TB", 1_099_511_627_776), ("GB", 1_073_741_824), ("MB", 1_048_576), ("KB", 1_024)]
        for (unit, size) in units where Double(bytes) >= size {
            return String(format: "%.2f %@", Double(bytes) / size, unit)
        }
        return "\(bytes) B"
    }

    private static func date(
        in name: String,
        calendar: Calendar
    ) -> (text: String, end: Date)? {
        guard let regex = try? NSRegularExpression(pattern: datePattern),
              let match = regex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)),
              let yearRange = Range(match.range(at: 1), in: name),
              let monthRange = Range(match.range(at: 2), in: name),
              let dayRange = Range(match.range(at: 3), in: name),
              let year = Int(name[yearRange]),
              let month = Int(name[monthRange]),
              let day = Int(name[dayRange]),
              (1...12).contains(month), (1...31).contains(day),
              let start = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              calendar.component(.day, from: start) == day,
              let next = calendar.date(byAdding: .day, value: 1, to: start)
        else { return nil }
        let text = String(format: "%04d-%02d-%02d", year, month, day)
        return (text, next.addingTimeInterval(-1))
    }
}

extension ProfileConfigurationSummary {
    /// The notices among the profile's proxy entries, read once per call.
    public var subscriptionNotice: SubscriptionNoticeSummary? {
        SubscriptionNoticeSummary.extract(from: subscriptionNoticeNames)
    }

    /// The group most traffic leaves through: the target of the catch-all
    /// `MATCH` rule when it is a `select` group, else the first `select`
    /// group a rule names, else the first `select` group, else the first
    /// group. Groups in `excluding` (custom groups added by the user) are
    /// never chosen, so adding one cannot take over the menu bar, the
    /// Proxies page default or the GLOBAL selector. No member-count cap.
    public func primaryOutboundGroup(excluding excluded: Set<String> = []) -> String? {
        let candidates = proxyGroups.filter { !excluded.contains($0.name) }
        let selectable = candidates.filter {
            $0.strategy.caseInsensitiveCompare("select") == .orderedSame
        }
        let names = Set(selectable.map(\.name))
        let ruleSource = allRules.isEmpty ? rules : allRules
        if let catchAll = ruleSource.last(where: {
            $0.kind.caseInsensitiveCompare("MATCH") == .orderedSame
        }), names.contains(catchAll.target) {
            return catchAll.target
        }
        if let named = ruleSource.first(where: { names.contains($0.target) }) {
            return named.target
        }
        return selectable.first?.name ?? candidates.first?.name
    }

    /// The primary user-facing node-selection group: unwraps wrapper `select`
    /// groups (such as ACL4SSR `🐟 漏网之鱼` -> `🚀 节点选择`) up to 3 hops until
    /// reaching a `select` group that contains at least one direct leaf proxy
    /// (not another group name and not a built-in target/notice). Falls back to
    /// `primaryOutboundGroup(excluding:)` when no deeper `select` child exists.
    public func primaryNodeSelectionGroup(
        persistedSelections: [String: String] = [:],
        excluding excluded: Set<String> = []
    ) -> String? {
        guard var current = primaryOutboundGroup(excluding: excluded) else {
            return nil
        }
        let groupByName = Dictionary(
            proxyGroups.map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let allGroupNames = Set(proxyGroups.map(\.name))

        func hasDirectLeafProxy(_ group: ProxyGroupConfigurationSummary) -> Bool {
            group.members.contains { member in
                InitialProxySelectionPolicy.isRouteCandidate(member)
                    && !allGroupNames.contains(member)
            }
        }

        var visited: Set<String> = []
        for _ in 0..<3 {
            guard visited.insert(current).inserted,
                  let currentGroup = groupByName[current] else {
                break
            }
            if hasDirectLeafProxy(currentGroup) {
                return current
            }
            let isSelectableChild: (String) -> Bool = { member in
                guard !excluded.contains(member),
                      !visited.contains(member),
                      let child = groupByName[member] else {
                    return false
                }
                return child.strategy.caseInsensitiveCompare("select") == .orderedSame
            }
            if let persisted = persistedSelections[current],
               isSelectableChild(persisted) {
                current = persisted
            } else if let firstChild = currentGroup.members.first(where: isSelectableChild) {
                current = firstChild
            } else {
                break
            }
        }
        return current
    }
}
