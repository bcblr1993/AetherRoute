import Foundation

/// Runtime platform synthesis for transparent domestic network acceleration and
/// lossless proxy routing.
///
/// Third-party subscription profiles often end with `MATCH,PROXY` and lack rules
/// for Apple services, domestic CDNs, and domestic update endpoints. In addition,
/// fallback resolvers querying overseas Anycast servers often resolve domestic
/// domains to overseas endpoints or assign fake IPs that fail `GEOIP,CN`.
///
/// `DomesticRoutingOptimizer` transforms the profile YAML in memory at launch:
/// 1. Configures `dns:` with `enhanced-mode: fake-ip`, domestic nameservers,
///    and directed `nameserver-policy` mappings.
/// 2. Injects domestic, Apple, Microsoft update, NTP, and captive portal domains into `fake-ip-filter`.
/// 3. Injects high-priority `DIRECT` rules for LAN CIDRs, Apple CDN/update services,
///    Microsoft updates, domestic CDNs/mirrors, and `GEOSITE,apple`/`GEOSITE,cn`.
/// 4. Injects `GEOIP,CN,DIRECT` before the final `MATCH` rule.
/// 5. Strictly preserves all existing proxies, proxy-groups, and user selections.
/// 6. Operates losslessly: disk storage remains 100% untouched.
public enum DomesticRoutingOptimizer {

    public static let userDefaultsKey = "AetherRoute.DomesticOptimizationEnabled"

    public static var isEnabled: Bool {
        if let standardValue = UserDefaults.standard.object(forKey: userDefaultsKey) as? Bool {
            return standardValue
        }
        return true
    }

    public static func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: userDefaultsKey)
    }

    // MARK: - Predefined Rule Lists

    /// Mandatory loopback protection rules injected at the very top of `rules:`
    /// (ahead of `AETHER-APP` / `PROCESS-NAME` and custom destination rules) so
    /// local loopback traffic (`127.0.0.0/8`, `::1`, `localhost`, `*.localhost`)
    /// is never sent to a remote proxy server even when an application rule
    /// routes a whole desktop client through a proxy group.
    public static let loopbackProtectionRules: [String] = [
        "DOMAIN,localhost,DIRECT",
        "DOMAIN-SUFFIX,localhost,DIRECT",
        "IP-CIDR,127.0.0.0/8,DIRECT,no-resolve",
        "IP-CIDR6,::1/128,DIRECT,no-resolve",
    ]

    public static let highPriorityBypassRules: [String] = [
        "DOMAIN,localhost,DIRECT",
        "DOMAIN-SUFFIX,localhost,DIRECT",
        "IP-CIDR,127.0.0.0/8,DIRECT,no-resolve",
        "IP-CIDR,10.0.0.0/8,DIRECT,no-resolve",
        "IP-CIDR,172.16.0.0/12,DIRECT,no-resolve",
        "IP-CIDR,192.168.0.0/16,DIRECT,no-resolve",
        "IP-CIDR,100.64.0.0/10,DIRECT,no-resolve",
        "IP-CIDR6,::1/128,DIRECT,no-resolve",
        "IP-CIDR6,fc00::/7,DIRECT,no-resolve",
        "IP-CIDR6,fe80::/10,DIRECT,no-resolve",
        // Domestic public DNS resolver IPs (must stay DIRECT even when GeoIP mislabels Anycast IPs)
        "IP-CIDR,223.5.5.5/32,DIRECT,no-resolve",
        "IP-CIDR,223.6.6.6/32,DIRECT,no-resolve",
        "IP-CIDR,119.29.29.29/32,DIRECT,no-resolve",
        "IP-CIDR,114.114.114.114/32,DIRECT,no-resolve",
        // Tailscale & P2P / VPN Control Plane
        "DOMAIN-SUFFIX,tailscale.com,DIRECT",
        "DOMAIN-SUFFIX,ts.net,DIRECT",
        "DOMAIN-KEYWORD,tailscale,DIRECT",
        // Local developer container & virtualization hostnames
        "DOMAIN,host.docker.internal,DIRECT",
        "DOMAIN,gateway.docker.internal,DIRECT",
        "DOMAIN,kubernetes.docker.internal,DIRECT",
        "DOMAIN-SUFFIX,docker.internal,DIRECT",
        "DOMAIN-SUFFIX,orb.local,DIRECT",
        // Apple update & software delivery endpoints (high-bandwidth CDNs)
        "DOMAIN-SUFFIX,swcdn.apple.com,DIRECT",
        "DOMAIN-SUFFIX,updates.cdn-apple.com,DIRECT",
        "DOMAIN-SUFFIX,mensa.cdn-apple.com,DIRECT",
        "DOMAIN-SUFFIX,osxapps.itunes.apple.com,DIRECT",
        "DOMAIN-SUFFIX,oscdn.apple.com,DIRECT",
        "DOMAIN-SUFFIX,download.developer.apple.com,DIRECT",
        "DOMAIN-SUFFIX,aaplimg.com,DIRECT",
        "DOMAIN-SUFFIX,cdn-apple.com,DIRECT",
        "DOMAIN-SUFFIX,mzstatic.com,DIRECT",
        "DOMAIN-SUFFIX,apple.com,DIRECT",
        "DOMAIN-SUFFIX,icloud.com,DIRECT",
        "DOMAIN-SUFFIX,icloud-content.com,DIRECT",
        "DOMAIN-SUFFIX,me.com,DIRECT",
        "GEOSITE,apple,DIRECT",
        // Microsoft system updates
        "DOMAIN-SUFFIX,windowsupdate.com,DIRECT",
        "DOMAIN-SUFFIX,delivery.mp.microsoft.com,DIRECT",
        "DOMAIN-SUFFIX,update.microsoft.com,DIRECT",
        // Major domestic CDNs, cloud storage, and university mirrors
        "DOMAIN-SUFFIX,alicdn.com,DIRECT",
        "DOMAIN-SUFFIX,aliyun.com,DIRECT",
        "DOMAIN-SUFFIX,alipay.com,DIRECT",
        "DOMAIN-SUFFIX,taobao.com,DIRECT",
        "DOMAIN-SUFFIX,tmall.com,DIRECT",
        "DOMAIN-SUFFIX,qcloud.com,DIRECT",
        "DOMAIN-SUFFIX,myqcloud.com,DIRECT",
        "DOMAIN-SUFFIX,tencent.com,DIRECT",
        "DOMAIN-SUFFIX,qq.com,DIRECT",
        "DOMAIN-SUFFIX,wechat.com,DIRECT",
        "DOMAIN-SUFFIX,weixin.com,DIRECT",
        "DOMAIN-SUFFIX,weixinbridge.com,DIRECT",
        "DOMAIN-SUFFIX,servicewechat.com,DIRECT",
        "DOMAIN-SUFFIX,tenpay.com,DIRECT",
        "DOMAIN-SUFFIX,feishu.cn,DIRECT",
        "DOMAIN-SUFFIX,feishucdn.com,DIRECT",
        "DOMAIN-SUFFIX,larkoffice.com,DIRECT",
        "DOMAIN-SUFFIX,dingtalk.com,DIRECT",
        "DOMAIN-SUFFIX,dingtalkapps.com,DIRECT",
        "DOMAIN-SUFFIX,wps.cn,DIRECT",
        "DOMAIN-SUFFIX,wpscdn.cn,DIRECT",
        "DOMAIN-SUFFIX,kdocs.cn,DIRECT",
        "DOMAIN-SUFFIX,xiaohongshu.com,DIRECT",
        "DOMAIN-SUFFIX,xhscdn.com,DIRECT",
        "DOMAIN-SUFFIX,baidu.com,DIRECT",
        "DOMAIN-SUFFIX,bdimg.com,DIRECT",
        "DOMAIN-SUFFIX,baidupcs.com,DIRECT",
        "DOMAIN-SUFFIX,bilibili.com,DIRECT",
        "DOMAIN-SUFFIX,bilivideo.com,DIRECT",
        "DOMAIN-SUFFIX,hdslb.com,DIRECT",
        "DOMAIN-SUFFIX,douyin.com,DIRECT",
        "DOMAIN-SUFFIX,douyinpic.com,DIRECT",
        "DOMAIN-SUFFIX,douyinstatic.com,DIRECT",
        "DOMAIN-SUFFIX,douyincdn.com,DIRECT",
        "DOMAIN-SUFFIX,163.com,DIRECT",
        "DOMAIN-SUFFIX,126.net,DIRECT",
        "DOMAIN-SUFFIX,netease.com,DIRECT",
        "DOMAIN-SUFFIX,jd.com,DIRECT",
        "DOMAIN-SUFFIX,weibo.com,DIRECT",
        "DOMAIN-SUFFIX,zhihu.com,DIRECT",
        "DOMAIN-SUFFIX,zhimg.com,DIRECT",
        "DOMAIN-SUFFIX,tsinghua.edu.cn,DIRECT",
        "DOMAIN-SUFFIX,ustc.edu.cn,DIRECT",
        "DOMAIN-SUFFIX,sjtug.org,DIRECT",
        "DOMAIN-SUFFIX,bfsu.edu.cn,DIRECT",
        "GEOSITE,cn,DIRECT",
    ]

    public static let fallbackDirectRule = "GEOIP,CN,DIRECT"

    public static let fakeIPFilterDomains: [String] = [
        "+.lan",
        "*.lan",
        "+.localdomain",
        "*.localdomain",
        "*.example",
        "*.invalid",
        "+.localhost",
        "*.localhost",
        "*.test",
        "+.local",
        "*.local",
        "*.home.arpa",
        "*.tailscale.com",
        "*.ts.net",
        "host.docker.internal",
        "gateway.docker.internal",
        "kubernetes.docker.internal",
        "*.docker.internal",
        "+.docker.internal",
        "*.orb.local",
        "+.orb.local",
        "captive.apple.com",
        "*.captive.apple.com",
        "time.*.com",
        "time.*.apple.com",
        "time1.apple.com",
        "time2.apple.com",
        "time3.apple.com",
        "time4.apple.com",
        "time5.apple.com",
        "time6.apple.com",
        "time7.apple.com",
        "time.asia.apple.com",
        "*.push.apple.com",
        "*.push-apple.com.akadns.net",
        "localhost.ptlogin2.qq.com",
        "*.apple.com",
        "*.cdn-apple.com",
        "*.aaplimg.com",
        "*.mzstatic.com",
        "*.apple-cloudkit.com",
        "*.apple-livephotoskit.com",
        "*.apple-mapkit.com",
        "*.appstore.com",
        "*.digicert.com",
        "*.icloud.com",
        "*.icloud-content.com",
        "*.me.com",
        "swcdn.apple.com",
        "updates.cdn-apple.com",
        "mensa.cdn-apple.com",
        "osxapps.itunes.apple.com",
        "oscdn.apple.com",
        "download.developer.apple.com",
        "*.windowsupdate.com",
        "*.delivery.mp.microsoft.com",
        "*.update.microsoft.com",
        "*.download.windowsupdate.com",
        "*.alicdn.com",
        "*.aliyun.com",
        "*.aliyuncs.com",
        "*.alipay.com",
        "*.alipayobjects.com",
        "*.taobao.com",
        "*.tmall.com",
        "*.qq.com",
        "+.qq.com",
        "work.weixin.qq.com",
        "*.qcloud.com",
        "*.myqcloud.com",
        "*.tencent.com",
        "*.wechat.com",
        "*.weixin.com",
        "*.weixinbridge.com",
        "*.servicewechat.com",
        "*.tenpay.com",
        "+.feishu.cn",
        "+.feishucdn.com",
        "+.larkoffice.com",
        "+.dingtalk.com",
        "+.dingtalkapps.com",
        "+.wps.cn",
        "+.wpscdn.cn",
        "+.kdocs.cn",
        "+.xiaohongshu.com",
        "+.xhscdn.com",
        "*.baidu.com",
        "*.bdimg.com",
        "*.baidupcs.com",
        "*.bilibili.com",
        "*.bilivideo.com",
        "*.hdslb.com",
        "*.douyin.com",
        "*.douyinpic.com",
        "*.douyinstatic.com",
        "*.douyincdn.com",
        "*.zijieapi.com",
        "*.bytegoofy.com",
        "*.volces.com",
        "*.163.com",
        "*.126.net",
        "*.netease.com",
        "*.jd.com",
        "*.360buyimg.com",
        "*.sina.com.cn",
        "*.weibo.com",
        "*.zhihu.com",
        "*.zhimg.com",
        "*.sohu.com",
        "*.kuaishou.com",
        "*.yximgs.com",
        "*.meituan.com",
        "*.dianping.com",
        "*.ele.me",
        "*.xiaomi.com",
        "*.mi.com",
        "*.huawei.com",
        "*.vmall.com",
        "*.tsinghua.edu.cn",
        "*.ustc.edu.cn",
        "*.sjtug.org",
        "*.bfsu.edu.cn",
    ]

    public static let domesticNameservers: [String] = [
        "223.5.5.5",
        "119.29.29.29",
    ]

    public static let domesticNameserverPolicies: [(String, String)] = [
        ("'+.apple.com'", "223.5.5.5"),
        ("'+.cdn-apple.com'", "223.5.5.5"),
        ("'+.aaplimg.com'", "223.5.5.5"),
        ("'+.mzstatic.com'", "223.5.5.5"),
        ("'+.windowsupdate.com'", "223.5.5.5"),
        ("'+.alicdn.com'", "223.5.5.5"),
        ("'+.qq.com'", "119.29.29.29"),
        ("'+.weixin.com'", "119.29.29.29"),
        ("'+.wechat.com'", "119.29.29.29"),
        ("'+.tencent.com'", "119.29.29.29"),
        ("'+.qcloud.com'", "119.29.29.29"),
        ("'+.myqcloud.com'", "119.29.29.29"),
        ("'+.bdimg.com'", "119.29.29.29"),
        ("'+.bilivideo.com'", "119.29.29.29"),
        ("'+.feishu.cn'", "119.29.29.29"),
        ("'+.larkoffice.com'", "119.29.29.29"),
        ("'+.dingtalk.com'", "223.5.5.5"),
        ("'+.wps.cn'", "223.5.5.5"),
        ("'+.kdocs.cn'", "223.5.5.5"),
        ("'+.xiaohongshu.com'", "119.29.29.29"),
        ("'+.tsinghua.edu.cn'", "223.5.5.5"),
        ("'+.ustc.edu.cn'", "223.5.5.5"),
    ]

    private static let domesticGeoSiteNameserverPolicies: [(String, [String])] = [
        ("geosite:apple", domesticNameservers),
        ("geosite:cn", domesticNameservers),
    ]

    // MARK: - Optimization API

    public static var defaultProviderBaseDirectoryURL: URL? {
        // Unbundled CLI / swiftc verifier targets lack an Info.plist App Group key;
        // skip container staging there instead of tripping AppConstants' precondition.
        guard let appGroup = AppConstants.optionalIdentityValue(
            AppConstants.appGroupInfoKey
        ) else {
            return nil
        }
        return FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("Library/Application Support/AetherRoute", isDirectory: true)
    }

    /// Optimizes the provided raw YAML configuration for domestic download speed and
    /// Apple services acceleration while preserving proxy routing for foreign domains,
    /// with mandatory loopback protection rules injected at priority #1 and user
    /// custom rules injected immediately after.
    public static func optimizedProfile(
        for yaml: String,
        customRules: [CustomRule] = [],
        remoteRules: [String] = [],
        enableDomesticDirect: Bool = true,
        providerBaseDirectoryURL: URL? = defaultProviderBaseDirectoryURL,
        bypassPolicy: BypassPolicy = .empty
    ) -> String {
        guard !yaml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return yaml }
        let lines = ProfileRuntimeYAML.canonicalize(yaml).components(separatedBy: "\n")
        guard !lines.isEmpty else { return yaml }

        let effectiveCustomRules = bypassPolicy.packetTunnelDomainRules + customRules
        let sections = parseTopLevelSections(from: lines)

        var resultLines: [String] = []

        let optimizedDNSLines: [String]? = enableDomesticDirect
            ? optimizeDNSSection(
                sections["dns"],
                customRules: effectiveCustomRules,
                extraFakeIPFilters: bypassPolicy.fakeIPFilterPatterns
            )
            : sections["dns"]
        var expandedOrDroppedProviders = Set<String>()
        let (parsedRuleProviders, providerOrder) = parseRuleProvidersSection(sections["rule-providers"])
        let effectiveRemoteRules = filterLegacyPollutedRemoteRules(
            remoteRules,
            parsedRuleProviders: parsedRuleProviders,
            profileYAML: yaml,
            providerBaseDirectoryURL: providerBaseDirectoryURL
        )
        let stagedRuleProviders = resolveStagedRuleProviders(
            parsedRuleProviders,
            baseDirectoryURL: providerBaseDirectoryURL
        )
        let optimizedRuleLines = optimizeRulesSection(
            sections["rules"],
            customRules: effectiveCustomRules,
            remoteRules: effectiveRemoteRules,
            enableDomesticDirect: enableDomesticDirect,
            ruleProviders: parsedRuleProviders,
            stagedRuleProviders: stagedRuleProviders,
            expandedOrDroppedProviders: &expandedOrDroppedProviders
        )

        var emittedSections = Set<String>()
        var preambleLineCount = 0

        for (key, sectionLines) in sections.orderedSections {
            if key == "_preamble_" {
                resultLines.append(contentsOf: sectionLines)
                preambleLineCount = resultLines.count
                emittedSections.insert(key)
            } else if key == "dns" {
                if let optimizedDNSLines {
                    resultLines.append(contentsOf: optimizedDNSLines)
                }
                emittedSections.insert("dns")
            } else if key == "rules" {
                continue
            } else if key == "rule-providers" {
                let sanitizedProviders = sanitizeRuleProvidersSection(
                    sectionLines,
                    providers: parsedRuleProviders,
                    order: providerOrder,
                    stagedRuleProviders: stagedRuleProviders,
                    droppedOrExpanded: expandedOrDroppedProviders
                )
                if !sanitizedProviders.isEmpty {
                    if !emittedSections.contains("dns"), let optimizedDNSLines {
                        resultLines.append(contentsOf: optimizedDNSLines)
                        emittedSections.insert("dns")
                    }
                    resultLines.append(contentsOf: sanitizedProviders)
                    emittedSections.insert(key)
                }
            } else if key == "proxy-providers" {
                if !emittedSections.contains("dns"), let optimizedDNSLines {
                    resultLines.append(contentsOf: optimizedDNSLines)
                    emittedSections.insert("dns")
                }
                resultLines.append(contentsOf: sanitizeProxyProvidersSection(
                    sectionLines,
                    baseDirectoryURL: providerBaseDirectoryURL
                ))
                emittedSections.insert(key)
            } else if key == "proxies" || key == "proxy-groups" {
                if !emittedSections.contains("dns"), let optimizedDNSLines {
                    resultLines.append(contentsOf: optimizedDNSLines)
                    emittedSections.insert("dns")
                }
                resultLines.append(contentsOf: sectionLines)
                emittedSections.insert(key)
            } else {
                resultLines.append(contentsOf: sectionLines)
                emittedSections.insert(key)
            }
        }

        if !emittedSections.contains("dns"), let optimizedDNSLines {
            resultLines.insert(contentsOf: optimizedDNSLines, at: preambleLineCount)
            emittedSections.insert("dns")
        }

        resultLines.append(contentsOf: optimizedRuleLines)
        emittedSections.insert("rules")

        var output = resultLines.joined(separator: "\n")
        if !output.hasSuffix("\n") {
            output.append("\n")
        }
        if !enableDomesticDirect && !bypassPolicy.domains.isEmpty {
            output = bypassPolicy.applyingPacketTunnelDomainBypass(to: output)
        }
        return output
    }

    // MARK: - Section Parsing

    private struct OrderedSectionMap {
        var orderedSections: [(String, [String])] = []
        var sectionMap: [String: [String]] = [:]

        subscript(key: String) -> [String]? {
            get { sectionMap[key] }
            set {
                sectionMap[key] = newValue
                if let idx = orderedSections.firstIndex(where: { $0.0 == key }) {
                    if let val = newValue {
                        orderedSections[idx] = (key, val)
                    } else {
                        orderedSections.remove(at: idx)
                    }
                } else if let val = newValue {
                    orderedSections.append((key, val))
                }
            }
        }
    }

    private static func canonicalSectionKey(_ rawKey: String) -> String {
        let lower = rawKey.lowercased()
        switch lower {
        case "proxy", "proxies":
            return "proxies"
        case "proxy-group", "proxy-groups", "proxy group", "proxy groups":
            return "proxy-groups"
        case "rule", "rules":
            return "rules"
        case "rule-provider", "rule-providers", "rule provider", "rule providers":
            return "rule-providers"
        case "proxy-provider", "proxy-providers", "proxy provider", "proxy providers":
            return "proxy-providers"
        case "dns":
            return "dns"
        default:
            return lower
        }
    }

    private static func parseTopLevelSections(from lines: [String]) -> OrderedSectionMap {
        var result = OrderedSectionMap()
        var currentSection: String?
        var currentLines: [String] = []

        func finishSection() {
            if let section = currentSection {
                result[section] = currentLines
            } else if !currentLines.isEmpty {
                result["_preamble_"] = currentLines
            }
            currentLines.removeAll(keepingCapacity: true)
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let isComment = trimmed.hasPrefix("#")
            let isListItem = trimmed.hasPrefix("-")
            let isIndent = line.hasPrefix(" ") || line.hasPrefix("\t")

            if !isIndent, !isComment, !isListItem, let colonIndex = line.firstIndex(of: ":") {
                let rawKeyCandidate = String(line[..<colonIndex]).trimmingCharacters(in: .whitespaces)
                if !rawKeyCandidate.isEmpty {
                    finishSection()
                    let canonicalKey = canonicalSectionKey(rawKeyCandidate)
                    currentSection = canonicalKey
                    let remainder = String(line[colonIndex...]).trimmingCharacters(in: .whitespaces)
                    let normalizedLine = (remainder == ":" && canonicalKey != rawKeyCandidate)
                        ? "\(canonicalKey):"
                        : line
                    currentLines.append(normalizedLine)
                    continue
                }
            }
            currentLines.append(line)
        }
        finishSection()
        return result
    }

    // MARK: - DNS Section Optimization

    private static func optimizeDNSSection(
        _ existingLines: [String]?,
        customRules: [CustomRule] = [],
        extraFakeIPFilters: [String] = []
    ) -> [String] {
        guard let lines = existingLines, !lines.isEmpty else {
            return defaultDNSBlock(customRules: customRules, extraFakeIPFilters: extraFakeIPFilters)
        }

        var existingNameservers: [String] = []
        var existingDefaultNameservers: [String] = []
        var existingProxyServerNameservers: [String] = []
        var existingFallbacks: [String] = []
        var existingFakeIPFilters: [String] = []
        // Every resolver the profile lists for a key, in order. Block-style
        // lists arrive one item per line after a bare `key:`.
        var existingPolicies: [(String, [String])] = []
        var fallbackFilterIPCIDRs: [String] = []
        var fallbackFilterDomains: [String] = []
        var fallbackFilterGeosites: [String] = []
        var otherDNSProps: [String] = []
        var otherDNSBlocks: [(key: String, baseChildIndent: Int?, lines: [String])] = []

        var childIndent: Int?
        var currentField: String?
        var pendingPolicyIndex: Int?
        var pendingFallbackSubfield: String?
        var activeUnknownBlockIndex: Int?

        func recordDNSRootKeyValue(key: String, val: String, allowBlockStart: Bool) {
            let lowerKey = key.lowercased()
            currentField = lowerKey
            pendingPolicyIndex = nil
            pendingFallbackSubfield = nil
            activeUnknownBlockIndex = nil

            switch lowerKey {
            case "enable", "enhanced-mode", "fake-ip-range":
                return
            case "nameserver":
                if !val.isEmpty {
                    existingNameservers.append(contentsOf: parseFlowList(val))
                }
                return
            case "default-nameserver":
                if !val.isEmpty {
                    existingDefaultNameservers.append(contentsOf: parseFlowList(val))
                }
                return
            case "proxy-server-nameserver":
                if !val.isEmpty {
                    existingProxyServerNameservers.append(contentsOf: parseFlowList(val))
                }
                return
            case "fallback":
                if !val.isEmpty {
                    existingFallbacks.append(contentsOf: parseFlowList(val))
                }
                return
            case "fake-ip-filter":
                if !val.isEmpty {
                    existingFakeIPFilters.append(contentsOf: parseFlowList(val))
                }
                return
            case "nameserver-policy":
                if !val.isEmpty {
                    existingPolicies.append(contentsOf: parseFlowPolicy(val).map {
                        ($0.0, normalizePolicyResolverValues($0.1))
                    })
                }
                return
            case "fallback-filter":
                if !val.isEmpty, val.hasPrefix("{"), val.hasSuffix("}") {
                    for (subKey, subVal) in parseFlowPolicy(val) {
                        switch subKey.lowercased() {
                        case "ipcidr":
                            fallbackFilterIPCIDRs.append(contentsOf: parseFlowList(subVal))
                        case "domain":
                            fallbackFilterDomains.append(contentsOf: parseFlowList(subVal))
                        case "geosite":
                            fallbackFilterGeosites.append(contentsOf: parseFlowList(subVal))
                        default:
                            break
                        }
                    }
                }
                return
            default:
                if !val.isEmpty {
                    otherDNSProps.append("  \(key): \(val)")
                } else if allowBlockStart {
                    otherDNSBlocks.append((key: key, baseChildIndent: nil, lines: []))
                    activeUnknownBlockIndex = otherDNSBlocks.count - 1
                }
                return
            }
        }

        if let firstLine = lines.first {
            let firstTrimmed = stripInlineComment(firstLine.trimmingCharacters(in: .whitespaces))
            if let (headerKey, headerVal) = parseKeyAndValue(firstTrimmed),
               headerKey.lowercased() == "dns",
               headerVal.hasPrefix("{"),
               headerVal.hasSuffix("}") {
                for (flowKey, flowVal) in parseFlowPolicy(headerVal) {
                    recordDNSRootKeyValue(key: flowKey, val: flowVal, allowBlockStart: false)
                }
            }
        }

        for line in lines.dropFirst() { // Skip "dns:"
            let trimmed = stripInlineComment(line.trimmingCharacters(in: .whitespaces))
            if trimmed.isEmpty || trimmed.hasPrefix("#") {
                continue
            }

            let leadingIndent = line.prefix(while: { $0 == " " || $0 == "\t" }).count
            if childIndent == nil, !trimmed.hasPrefix("-") {
                childIndent = leadingIndent
            }

            if !trimmed.hasPrefix("-"), leadingIndent <= (childIndent ?? 2) {
                if let (key, val) = parseKeyAndValue(trimmed) {
                    recordDNSRootKeyValue(key: key, val: val, allowBlockStart: true)
                    continue
                }
            }

            if let blockIdx = activeUnknownBlockIndex {
                if otherDNSBlocks[blockIdx].baseChildIndent == nil {
                    otherDNSBlocks[blockIdx].baseChildIndent = leadingIndent
                }
                let baseIndent = otherDNSBlocks[blockIdx].baseChildIndent ?? leadingIndent
                let relativeIndent = max(0, leadingIndent - baseIndent)
                let indentPrefix = String(repeating: " ", count: 4 + relativeIndent)
                if trimmed.hasPrefix("-") {
                    let item = stripInlineComment(trimmed.dropFirst().trimmingCharacters(in: .whitespaces))
                    if !item.isEmpty {
                        otherDNSBlocks[blockIdx].lines.append("\(indentPrefix)- \(item)")
                    }
                } else {
                    otherDNSBlocks[blockIdx].lines.append("\(indentPrefix)\(trimmed)")
                }
                continue
            }

            if let field = currentField {
                if field == "fallback-filter" {
                    if !trimmed.hasPrefix("-"), let (subKey, subVal) = parseKeyAndValue(trimmed) {
                        pendingFallbackSubfield = subKey.lowercased()
                        if !subVal.isEmpty {
                            let items = parseFlowList(subVal)
                            switch pendingFallbackSubfield {
                            case "ipcidr": fallbackFilterIPCIDRs.append(contentsOf: items)
                            case "domain": fallbackFilterDomains.append(contentsOf: items)
                            case "geosite": fallbackFilterGeosites.append(contentsOf: items)
                            default: break
                            }
                        }
                    } else if trimmed.hasPrefix("-"), let subField = pendingFallbackSubfield {
                        let cleanItem = unquote(stripInlineComment(trimmed.dropFirst().trimmingCharacters(in: .whitespaces)))
                        if !cleanItem.isEmpty {
                            switch subField {
                            case "ipcidr": fallbackFilterIPCIDRs.append(cleanItem)
                            case "domain": fallbackFilterDomains.append(cleanItem)
                            case "geosite": fallbackFilterGeosites.append(cleanItem)
                            default: break
                            }
                        }
                    }
                    continue
                }

                if trimmed.hasPrefix("-") {
                    let item = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                    let cleanItem = unquote(stripInlineComment(item))
                    guard !cleanItem.isEmpty else { continue }
                    switch field {
                    case "nameserver":
                        existingNameservers.append(cleanItem)
                    case "default-nameserver":
                        existingDefaultNameservers.append(cleanItem)
                    case "proxy-server-nameserver":
                        existingProxyServerNameservers.append(cleanItem)
                    case "fallback":
                        existingFallbacks.append(cleanItem)
                    case "fake-ip-filter":
                        existingFakeIPFilters.append(cleanItem)
                    case "nameserver-policy":
                        if let index = pendingPolicyIndex {
                            existingPolicies[index].1.append(cleanItem)
                        }
                    default:
                        break
                    }
                    continue
                } else if field == "nameserver-policy" {
                    if let (k, v) = parsePolicyLine(trimmed) {
                        if v.isEmpty {
                            existingPolicies.append((k, []))
                            pendingPolicyIndex = existingPolicies.count - 1
                        } else {
                            pendingPolicyIndex = nil
                            existingPolicies.append((k, normalizePolicyResolverValues(v)))
                        }
                    }
                    continue
                }
            }
        }

        var output: [String] = ["dns:"]
        output.append("  enable: true")
        output.append("  enhanced-mode: fake-ip")
        output.append("  fake-ip-range: 198.18.0.1/16")

        var mergedNameservers: [String] = []
        for ns in domesticNameservers {
            if !mergedNameservers.contains(ns) {
                mergedNameservers.append(ns)
            }
        }
        for ns in existingNameservers {
            if !mergedNameservers.contains(ns) {
                mergedNameservers.append(ns)
            }
        }
        output.append("  nameserver:")
        for ns in mergedNameservers {
            output.append("    - \(formatYAMLListScalar(ns))")
        }

        var mergedFallbacks: [String] = existingFallbacks
        if mergedFallbacks.isEmpty {
            mergedFallbacks = ["1.1.1.1", "8.8.8.8"]
        }
        output.append("  fallback:")
        for fb in mergedFallbacks {
            output.append("    - \(formatYAMLListScalar(fb))")
        }

        var mergedFakeIP: [String] = []
        var fakeIPSet = Set<String>()
        for domain in fakeIPFilterDomains + extraFakeIPFilters {
            if !fakeIPSet.contains(domain) {
                fakeIPSet.insert(domain)
                mergedFakeIP.append(domain)
            }
        }
        for rule in customRules where rule.isEnabled && rule.target.isDirect {
            let directDomain: String?
            switch rule.kind {
            case .domain:
                directDomain = rule.value
            case .domainSuffix:
                directDomain = rule.value.hasPrefix(".") ? "*\(rule.value)" : "*.\(rule.value)"
            default:
                directDomain = nil
            }
            if let d = directDomain, !fakeIPSet.contains(d) {
                fakeIPSet.insert(d)
                mergedFakeIP.append(d)
            }
        }
        for domain in existingFakeIPFilters {
            if !fakeIPSet.contains(domain) {
                fakeIPSet.insert(domain)
                mergedFakeIP.append(domain)
            }
        }
        output.append("  fake-ip-filter:")
        for domain in mergedFakeIP {
            output.append("    - '\(domain.replacingOccurrences(of: "'", with: "''"))'")
        }

        let overseasPublicPlaintextDNS: Set<String> = [
            "8.8.8.8", "8.8.4.4", "1.1.1.1", "1.0.0.1", "9.9.9.9",
        ]
        var userPoliciesByKey: [String: [String]] = [:]
        var userOrder: [String] = []
        for (k, values) in existingPolicies {
            let trimmedK = unquote(k)
            let cleanK = trimmedK.lowercased().hasPrefix("geosite:") ? trimmedK.lowercased() : trimmedK
            guard !cleanK.isEmpty else { continue }
            let cleanValues = values.map(unquote).filter { !$0.isEmpty }
            guard !cleanValues.isEmpty else { continue }
            if userPoliciesByKey[cleanK] == nil {
                userOrder.append(cleanK)
            }
            userPoliciesByKey[cleanK] = cleanValues
        }

        var mergedPolicies: [(String, [String])] = []
        var policyKeys = Set<String>()
        func mergeDefaultPolicy(rawKey: String, defaultResolvers: [String]) {
            let cleanKey = unquote(rawKey)
            guard policyKeys.insert(cleanKey).inserted else { return }
            if let userValues = userPoliciesByKey[cleanKey] {
                let allForeignPlaintext = userValues.allSatisfy {
                    overseasPublicPlaintextDNS.contains($0.lowercased())
                }
                mergedPolicies.append((
                    cleanKey,
                    allForeignPlaintext ? defaultResolvers : userValues
                ))
            } else {
                mergedPolicies.append((cleanKey, defaultResolvers))
            }
        }
        for (rawDomain, defaultResolver) in domesticNameserverPolicies {
            mergeDefaultPolicy(rawKey: rawDomain, defaultResolvers: [defaultResolver])
        }
        for (rawGeoSite, defaultResolvers) in domesticGeoSiteNameserverPolicies {
            mergeDefaultPolicy(rawKey: rawGeoSite, defaultResolvers: defaultResolvers)
        }
        for cleanK in userOrder where !policyKeys.contains(cleanK) {
            if let values = userPoliciesByKey[cleanK] {
                policyKeys.insert(cleanK)
                mergedPolicies.append((cleanK, values))
            }
        }
        appendNameserverPolicies(mergedPolicies, to: &output)

        output.append("  fallback-filter:")
        output.append("    geoip: true")
        output.append("    geoip-code: CN")
        var mergedIPCIDRs = ["240.0.0.0/4"]
        for cidr in fallbackFilterIPCIDRs where !cidr.isEmpty && !mergedIPCIDRs.contains(cidr) {
            mergedIPCIDRs.append(cidr)
        }
        output.append("    ipcidr:")
        for cidr in mergedIPCIDRs {
            output.append("      - \(cidr)")
        }
        var uniqueDomains: [String] = []
        for domain in fallbackFilterDomains where !domain.isEmpty && !uniqueDomains.contains(domain) {
            uniqueDomains.append(domain)
        }
        if !uniqueDomains.isEmpty {
            output.append("    domain:")
            for domain in uniqueDomains {
                output.append("      - '\(domain.replacingOccurrences(of: "'", with: "''"))'")
            }
        }
        var uniqueGeosites: [String] = []
        for site in fallbackFilterGeosites where !site.isEmpty && !uniqueGeosites.contains(site) {
            uniqueGeosites.append(site)
        }
        if !uniqueGeosites.isEmpty {
            output.append("    geosite:")
            for site in uniqueGeosites {
                output.append("      - \(site)")
            }
        }

        for prop in otherDNSProps {
            output.append(prop)
        }
        for block in otherDNSBlocks where !block.lines.isEmpty {
            output.append("  \(block.key):")
            output.append(contentsOf: block.lines)
        }
        appendUniqueBlockList("default-nameserver", items: existingDefaultNameservers, to: &output)
        let proxyServerNameservers = existingProxyServerNameservers.isEmpty
            ? domesticNameservers
            : existingProxyServerNameservers
        appendUniqueBlockList("proxy-server-nameserver", items: proxyServerNameservers, to: &output)

        return output
    }

    private static func appendNameserverPolicies(_ policies: [(String, [String])], to output: inout [String]) {
        output.append("  nameserver-policy:")
        for (k, values) in policies {
            let cleanK = unquote(k)
            let cleanValues = values.map(unquote).filter { !$0.isEmpty }
            guard !cleanK.isEmpty, !cleanValues.isEmpty else { continue }
            let escapedK = cleanK.replacingOccurrences(of: "'", with: "''")
            let formattedKey = cleanK.contains(":")
                || cleanK.hasPrefix("+.")
                || cleanK.contains("*")
                || cleanK.contains("'")
                ? "'\(escapedK)'"
                : cleanK
            // One resolver stays a plain scalar so the common case reads the
            // same as before; several become a flow list, quoted so a `#` or
            // `,` inside a resolver URL survives.
            let formattedValue = cleanValues.count == 1
                ? formatYAMLListScalar(cleanValues[0])
                : "[" + cleanValues.map { "'\($0.replacingOccurrences(of: "'", with: "''"))'" }
                    .joined(separator: ", ") + "]"
            output.append("    \(formattedKey): \(formattedValue)")
        }
    }

    private static func appendUniqueBlockList(_ key: String, items: [String], to output: inout [String]) {
        var unique: [String] = []
        for item in items where !item.isEmpty && !unique.contains(item) {
            unique.append(item)
        }
        guard !unique.isEmpty else { return }
        output.append("  \(key):")
        for item in unique {
            output.append("    - \(formatYAMLListScalar(item))")
        }
    }

    private static func defaultDNSBlock(
        customRules: [CustomRule] = [],
        extraFakeIPFilters: [String] = []
    ) -> [String] {
        var output: [String] = [
            "dns:",
            "  enable: true",
            "  enhanced-mode: fake-ip",
            "  fake-ip-range: 198.18.0.1/16",
            "  nameserver:",
        ]
        for ns in domesticNameservers {
            output.append("    - \(formatYAMLListScalar(ns))")
        }
        output.append("  fallback:")
        output.append("    - 1.1.1.1")
        output.append("    - 8.8.8.8")
        output.append("  fake-ip-filter:")
        var mergedFakeIP: [String] = []
        var fakeIPSet = Set<String>()
        for domain in fakeIPFilterDomains + extraFakeIPFilters {
            if !fakeIPSet.contains(domain) {
                fakeIPSet.insert(domain)
                mergedFakeIP.append(domain)
            }
        }
        for rule in customRules where rule.isEnabled && rule.target.isDirect {
            let directDomain: String?
            switch rule.kind {
            case .domain:
                directDomain = rule.value
            case .domainSuffix:
                directDomain = rule.value.hasPrefix(".") ? "*\(rule.value)" : "*.\(rule.value)"
            default:
                directDomain = nil
            }
            if let d = directDomain, !fakeIPSet.contains(d) {
                fakeIPSet.insert(d)
                mergedFakeIP.append(d)
            }
        }
        for domain in mergedFakeIP {
            output.append("    - '\(domain.replacingOccurrences(of: "'", with: "''"))'")
        }
        let defaultPolicies = domesticNameserverPolicies.map { ($0.0, [$0.1]) }
            + domesticGeoSiteNameserverPolicies
        appendNameserverPolicies(defaultPolicies, to: &output)
        output.append("  fallback-filter:")
        output.append("    geoip: true")
        output.append("    geoip-code: CN")
        output.append("    ipcidr:")
        output.append("      - 240.0.0.0/4")
        appendUniqueBlockList("proxy-server-nameserver", items: domesticNameservers, to: &output)
        return output
    }

    // MARK: - Rules Section Optimization

    /// `AETHER-APP` is generated only from the user's application rules; one
    /// written into a profile is dropped rather than trusted.
    static func isApplicationRule(_ rule: String) -> Bool {
        rule.split(separator: ",", maxSplits: 1).first?
            .trimmingCharacters(in: .whitespaces)
            .uppercased() == CustomRuleKind.application.rawValue
    }

    // MARK: - Rule Provider & RULE-SET Normalization

    struct RuleProviderDef {
        let name: String
        var type: String = ""
        var behavior: String = ""
        var format: String = ""
        var url: String = ""
        var path: String = ""
        var interval: Int?
        var rawLines: [String] = []
    }

    struct RemoteRuleProviderSpec {
        let name: String
        let type: String
        let behavior: String
        let format: String
        let url: String
        let path: String
        let interval: Int?
    }

    struct RemoteProxyProviderSpec {
        let name: String
        let type: String
        let url: String
        let path: String
        let interval: Int?
    }

    struct StagedRuleProviderRewrite {
        let relativePath: String
        let format: RuleProviderFormat
    }

    static func extractRemoteRuleProviders(from yaml: String) -> [RemoteRuleProviderSpec] {
        let lines = ProfileRuntimeYAML.canonicalize(yaml).components(separatedBy: "\n")
        let sections = parseTopLevelSections(from: lines)
        let (parsed, order) = parseRuleProvidersSection(sections["rule-providers"])
        return order.compactMap { key in
            guard let def = parsed[key] else { return nil }
            return RemoteRuleProviderSpec(
                name: def.name,
                type: def.type,
                behavior: def.behavior,
                format: def.format,
                url: def.url,
                path: def.path,
                interval: def.interval
            )
        }
    }

    static func extractRemoteProxyProviders(from yaml: String) -> [RemoteProxyProviderSpec] {
        let lines = ProfileRuntimeYAML.canonicalize(yaml).components(separatedBy: "\n")
        let sections = parseTopLevelSections(from: lines)
        let (parsed, order) = parseRuleProvidersSection(sections["proxy-providers"])
        return order.compactMap { key in
            guard let def = parsed[key] else { return nil }
            return RemoteProxyProviderSpec(
                name: def.name,
                type: def.type,
                url: def.url,
                path: def.path,
                interval: def.interval
            )
        }
    }

    private static func parseRuleProvidersSection(_ existingLines: [String]?) -> ([String: RuleProviderDef], [String]) {
        guard let lines = existingLines, !lines.isEmpty else { return ([:], []) }
        var result: [String: RuleProviderDef] = [:]
        var order: [String] = []
        var currentDef: RuleProviderDef?

        func finishCurrent() {
            if let def = currentDef, !def.name.isEmpty {
                let lower = def.name.lowercased()
                if result[lower] == nil {
                    order.append(lower)
                }
                result[lower] = def
            }
            currentDef = nil
        }

        for line in lines.dropFirst() { // Skip "rule-providers:"
            let trimmed = stripInlineComment(line.trimmingCharacters(in: .whitespaces))
            guard !trimmed.isEmpty else { continue }
            let leadingSpaces = line.prefix(while: { $0 == " " }).count

            if leadingSpaces <= 2 && !trimmed.hasPrefix("-") {
                if let colonIdx = trimmed.firstIndex(of: ":") {
                    finishCurrent()
                    let name = unquote(String(trimmed[..<colonIdx]).trimmingCharacters(in: .whitespaces))
                    let remainder = String(trimmed[trimmed.index(after: colonIdx)...]).trimmingCharacters(in: .whitespaces)
                    var def = RuleProviderDef(name: name, rawLines: [line])
                    if remainder.hasPrefix("{") && remainder.hasSuffix("}") {
                        for pair in parseFlowPolicy(remainder) {
                            applyProviderField(pair.0.lowercased(), pair.1, to: &def)
                        }
                    }
                    currentDef = def
                    continue
                }
            }

            if var def = currentDef {
                def.rawLines.append(line)
                if leadingSpaces <= 4, let (key, val) = parseKeyAndValue(trimmed) {
                    applyProviderField(key.lowercased(), unquote(val), to: &def)
                }
                currentDef = def
            }
        }
        finishCurrent()
        return (result, order)
    }

    private static func applyProviderField(_ key: String, _ value: String, to def: inout RuleProviderDef) {
        let clean = unquote(value)
        switch key {
        case "type": def.type = clean.lowercased()
        case "behavior": def.behavior = clean.lowercased()
        case "format": def.format = clean.lowercased()
        case "url": def.url = clean
        case "path": def.path = clean
        case "interval": def.interval = Int(clean)
        default: break
        }
    }

    private static func filterLegacyPollutedRemoteRules(
        _ remoteRules: [String],
        parsedRuleProviders: [String: RuleProviderDef],
        profileYAML: String,
        providerBaseDirectoryURL: URL?
    ) -> [String] {
        guard !remoteRules.isEmpty,
              !parsedRuleProviders.isEmpty,
              let baseDir = providerBaseDirectoryURL else {
            return remoteRules
        }
        let ruleProvidersDir = baseDir.appendingPathComponent("RuleProviders", isDirectory: true)
        let metadataURL = ruleProvidersDir.appendingPathComponent("providers.json", isDirectory: false)
        guard FileManager.default.fileExists(atPath: metadataURL.path),
              let data = try? Data(contentsOf: metadataURL),
              let providers = try? JSONDecoder().decode([RuleProviderMetadata].self, from: data),
              !providers.isEmpty else {
            return remoteRules
        }
        let customIDs = RuleProviderEngine.loadUUIDSet(
            fileManager: .default,
            url: ruleProvidersDir.appendingPathComponent(RuleProviderEngine.customProviderIDsFilename)
        )
        let remoteSpecs = extractRemoteRuleProviders(from: profileYAML)
        let pollutedProviders = providers.filter {
            RuleProviderEngine.isLegacySubscriptionPollutedEntry(
                $0,
                userConfirmedCustomIDs: customIDs,
                remoteSpecs: remoteSpecs
            )
        }
        guard !pollutedProviders.isEmpty else {
            return remoteRules
        }
        let pollutedIDs = Set(pollutedProviders.map(\.id))
        let genuineProviders = providers.filter { $0.isEnabled && !pollutedIDs.contains($0.id) }
        let pollutedCompiled = Set(
            RuleProviderEngine.compileCachedRules(for: pollutedProviders, cacheDirectoryURL: ruleProvidersDir)
                .map { normalizedRuleString($0) }
        )
        let genuineCompiled = Set(
            RuleProviderEngine.compileCachedRules(for: genuineProviders, cacheDirectoryURL: ruleProvidersDir)
                .map { normalizedRuleString($0) }
        )
        let rulesToFilter = pollutedCompiled.subtracting(genuineCompiled)
        guard !rulesToFilter.isEmpty else {
            return remoteRules
        }
        return remoteRules.filter { !rulesToFilter.contains(normalizedRuleString($0)) }
    }

    private static func resolveStagedRuleProviders(
        _ providers: [String: RuleProviderDef],
        baseDirectoryURL: URL?
    ) -> [String: StagedRuleProviderRewrite] {
        guard let baseDirectoryURL else { return [:] }
        let rulesDir = baseDirectoryURL.appendingPathComponent("providers/rules", isDirectory: true)
        guard FileManager.default.fileExists(atPath: rulesDir.path) else { return [:] }

        var resolved: [String: StagedRuleProviderRewrite] = [:]
        for (lower, def) in providers {
            guard def.type == "http" || def.type == "file" else { continue }
            let preferredFormat: RuleProviderFormat
            if def.format == "mrs" || def.url.lowercased().hasSuffix(".mrs") || def.path.lowercased().hasSuffix(".mrs") {
                preferredFormat = .mrs
            } else if def.format == "text" || def.url.lowercased().hasSuffix(".txt") || def.path.lowercased().hasSuffix(".txt") {
                preferredFormat = .text
            } else {
                preferredFormat = .yaml
            }

            var candidates: [RuleProviderFormat] = [preferredFormat]
            for format in RuleProviderFormat.allCases where !candidates.contains(format) {
                candidates.append(format)
            }
            for format in candidates {
                let fileName = RuleProviderEngine.sanitizedProviderFileName(name: def.name, format: format)
                let fileURL = rulesDir.appendingPathComponent(fileName, isDirectory: false)
                if FileManager.default.fileExists(atPath: fileURL.path) {
                    resolved[lower] = StagedRuleProviderRewrite(
                        relativePath: "./providers/rules/\(fileName)",
                        format: format
                    )
                    break
                }
            }
        }
        return resolved
    }

    private static func sanitizeRuleProvidersSection(
        _ existingLines: [String]?,
        providers: [String: RuleProviderDef],
        order: [String],
        stagedRuleProviders: [String: StagedRuleProviderRewrite],
        droppedOrExpanded: Set<String>
    ) -> [String] {
        guard let lines = existingLines, !lines.isEmpty else { return [] }
        var retainedLines: [String] = []

        for key in order {
            guard let def = providers[key] else { continue }
            let lower = key
            if let staged = stagedRuleProviders[lower] {
                if retainedLines.isEmpty {
                    retainedLines.append("rule-providers:")
                }
                retainedLines.append("  \(def.name):")
                retainedLines.append("    type: file")
                if !def.behavior.isEmpty {
                    retainedLines.append("    behavior: \(def.behavior)")
                }
                retainedLines.append("    format: \(staged.format.rawValue)")
                retainedLines.append("    path: \(staged.relativePath)")
                if let interval = def.interval, interval > 0 {
                    retainedLines.append("    interval: \(interval)")
                }
                continue
            }
            if def.type == "http" || def.behavior == "classical" || droppedOrExpanded.contains(lower) {
                continue
            }
            if retainedLines.isEmpty {
                retainedLines.append("rule-providers:")
            }
            retainedLines.append(contentsOf: def.rawLines)
        }
        return retainedLines
    }

    private static func sanitizeProxyProvidersSection(
        _ existingLines: [String]?,
        baseDirectoryURL: URL?
    ) -> [String] {
        guard let lines = existingLines, !lines.isEmpty else { return [] }
        guard let baseDirectoryURL else { return lines }
        let proxiesDir = baseDirectoryURL.appendingPathComponent("providers/proxies", isDirectory: true)
        guard FileManager.default.fileExists(atPath: proxiesDir.path) else { return lines }

        let (providers, order) = parseRuleProvidersSection(lines)
        guard !order.isEmpty else { return lines }

        var output: [String] = [lines[0]]
        for key in order {
            guard let def = providers[key] else { continue }
            let fileName = ProxyProviderEngine.sanitizedProviderFileName(name: def.name)
            let stagedURL = proxiesDir.appendingPathComponent(fileName, isDirectory: false)
            guard def.type == "http", FileManager.default.fileExists(atPath: stagedURL.path) else {
                output.append(contentsOf: def.rawLines)
                continue
            }

            let relativePath = "./providers/proxies/\(fileName)"
            if let first = def.rawLines.first,
               let colonIdx = first.firstIndex(of: ":"),
               first[first.index(after: colonIdx)...].trimmingCharacters(in: .whitespaces).hasPrefix("{") {
                let remainder = String(first[first.index(after: colonIdx)...]).trimmingCharacters(in: .whitespaces)
                var preservedFlowPairs: [(String, String)] = []
                for (subKey, subVal) in parseFlowPolicy(remainder) {
                    let lowerSub = subKey.lowercased()
                    if ["type", "url", "path", "interval"].contains(lowerSub) {
                        continue
                    }
                    preservedFlowPairs.append((subKey, subVal))
                }
                output.append("  \(formatYAMLMappingKey(def.name)):")
                output.append("    type: file")
                output.append("    path: \(formatYAMLListScalar(relativePath))")
                if let interval = def.interval, interval > 0 {
                    output.append("    interval: \(interval)")
                }
                for (subKey, subVal) in preservedFlowPairs {
                    output.append("    \(subKey): \(subVal)")
                }
            } else {
                output.append(contentsOf: rewriteHTTPProviderLinesToFile(def.rawLines, relativePath: relativePath))
            }
        }
        return output
    }

    private static func rewriteHTTPProviderLinesToFile(
        _ rawLines: [String],
        relativePath: String
    ) -> [String] {
        guard let header = rawLines.first else { return rawLines }
        var rewritten: [String] = [header]
        var wroteType = false
        var wrotePath = false

        for line in rawLines.dropFirst() {
            let trimmed = stripInlineComment(line.trimmingCharacters(in: .whitespaces))
            let indentCount = line.prefix(while: { $0 == " " }).count
            if indentCount <= 4, let (key, _) = parseKeyAndValue(trimmed) {
                let lowerKey = key.lowercased()
                let indent = String(repeating: " ", count: max(4, indentCount))
                if lowerKey == "type" {
                    rewritten.append("\(indent)type: file")
                    wroteType = true
                    continue
                }
                if lowerKey == "url" {
                    continue
                }
                if lowerKey == "path" {
                    rewritten.append("\(indent)path: \(relativePath)")
                    wrotePath = true
                    continue
                }
            }
            rewritten.append(line)
        }
        if !wroteType {
            rewritten.insert("    type: file", at: 1)
        }
        if !wrotePath {
            rewritten.insert("    path: \(relativePath)", at: min(2, rewritten.count))
        }
        return rewritten
    }

    private static func synthesizeRules(
        forProviderName rawName: String,
        target: String,
        providerDef: RuleProviderDef?
    ) -> [String]? {
        let cleanTarget = unquote(target).trimmingCharacters(in: .whitespaces)
        guard !cleanTarget.isEmpty else { return nil }

        func normalizedKey(_ s: String) -> String {
            s.lowercased().filter { $0.isLetter || $0.isNumber }
        }

        func filenameStem(from pathOrURL: String) -> String {
            guard !pathOrURL.isEmpty else { return "" }
            let urlComponents = pathOrURL.split(separator: "/")
            guard let last = urlComponents.last else { return "" }
            let filename = String(last.split(separator: "?").first ?? last)
            let stem = String(filename.split(separator: ".").first ?? Substring(filename))
            return normalizedKey(stem)
        }

        var candidateKeys: Set<String> = [normalizedKey(rawName)]
        if let def = providerDef {
            candidateKeys.insert(normalizedKey(def.name))
            if !def.url.isEmpty {
                candidateKeys.insert(filenameStem(from: def.url))
            }
            if !def.path.isEmpty {
                candidateKeys.insert(filenameStem(from: def.path))
            }
        }

        func matchesAny(_ keywords: [String]) -> Bool {
            for kw in keywords {
                if candidateKeys.contains(kw) { return true }
            }
            return false
        }

        if matchesAny(["localareanetwork", "lan", "local", "private", "rfc1918", "lancidr", "privatecidr"]) {
            return [
                "IP-CIDR,192.168.0.0/16,\(cleanTarget),no-resolve",
                "IP-CIDR,10.0.0.0/8,\(cleanTarget),no-resolve",
                "IP-CIDR,172.16.0.0/12,\(cleanTarget),no-resolve",
                "IP-CIDR,127.0.0.0/8,\(cleanTarget),no-resolve",
                "IP-CIDR,100.64.0.0/10,\(cleanTarget),no-resolve",
                "DOMAIN-SUFFIX,local,\(cleanTarget)",
                "DOMAIN-SUFFIX,lan,\(cleanTarget)",
            ]
        }
        if matchesAny(["banad", "banprogramad", "baneasylist", "advertising", "reject", "ad", "ads", "categoryadsall", "categoryads"]) {
            return ["GEOSITE,category-ads-all,\(cleanTarget)"]
        }
        if matchesAny(["googlefcm", "fcm"]) {
            return [
                "GEOSITE,googlefcm,\(cleanTarget)",
                "GEOSITE,google,\(cleanTarget)",
            ]
        }
        if matchesAny(["googlecn", "google-cn"]) {
            return [
                "DOMAIN-SUFFIX,google.cn,\(cleanTarget)",
                "DOMAIN-SUFFIX,gstatic.cn,\(cleanTarget)",
                "DOMAIN-SUFFIX,google.com.hk,\(cleanTarget)",
            ]
        }
        if matchesAny(["steamcn", "steam-cn"]) {
            return [
                "DOMAIN-SUFFIX,steamserver.net,\(cleanTarget)",
                "DOMAIN-SUFFIX,steampowered.com.8686c.com,\(cleanTarget)",
                "DOMAIN-SUFFIX,csgo.wmsj.cn,\(cleanTarget)",
                "DOMAIN-SUFFIX,dota2.wmsj.cn,\(cleanTarget)",
            ]
        }
        if matchesAny(["steam"]) {
            return ["GEOSITE,steam,\(cleanTarget)"]
        }
        if matchesAny(["onedrive"]) {
            return [
                "GEOSITE,onedrive,\(cleanTarget)",
                "GEOSITE,microsoft,\(cleanTarget)",
            ]
        }
        if matchesAny(["microsoft", "ms"]) {
            return ["GEOSITE,microsoft,\(cleanTarget)"]
        }
        if matchesAny(["apple", "icloud"]) {
            return ["GEOSITE,apple,\(cleanTarget)"]
        }
        if matchesAny(["telegram", "tg", "telegramcidr"]) {
            return [
                "GEOSITE,telegram,\(cleanTarget)",
                "IP-CIDR,91.108.4.0/22,\(cleanTarget),no-resolve",
                "IP-CIDR,91.108.8.0/21,\(cleanTarget),no-resolve",
                "IP-CIDR,91.108.16.0/21,\(cleanTarget),no-resolve",
                "IP-CIDR,91.108.56.0/22,\(cleanTarget),no-resolve",
                "IP-CIDR,149.154.160.0/20,\(cleanTarget),no-resolve",
            ]
        }
        if matchesAny(["gemini"]) {
            return [
                "GEOSITE,google-gemini,\(cleanTarget)",
                "GEOSITE,google,\(cleanTarget)",
                "GEOSITE,category-ai-!cn,\(cleanTarget)",
            ]
        }
        if matchesAny(["copilot"]) {
            return [
                "GEOSITE,openai,\(cleanTarget)",
                "GEOSITE,microsoft,\(cleanTarget)",
                "GEOSITE,category-ai-!cn,\(cleanTarget)",
            ]
        }
        if matchesAny(["openai", "chatgpt", "ai", "claude", "anthropic"]) {
            return [
                "GEOSITE,openai,\(cleanTarget)",
                "GEOSITE,category-ai-!cn,\(cleanTarget)",
                "GEOSITE,anthropic,\(cleanTarget)",
            ]
        }
        if matchesAny(["netflix"]) {
            return ["GEOSITE,netflix,\(cleanTarget)"]
        }
        if matchesAny(["proxymedia", "globalmedia", "foreignmedia", "media"]) {
            return [
                "GEOSITE,youtube,\(cleanTarget)",
                "GEOSITE,netflix,\(cleanTarget)",
                "GEOSITE,disney,\(cleanTarget)",
                "GEOSITE,spotify,\(cleanTarget)",
                "GEOSITE,tiktok,\(cleanTarget)",
                "GEOSITE,category-media,\(cleanTarget)",
            ]
        }
        if matchesAny(["proxylite", "proxygfwlist", "gfw", "gfwlist", "global", "proxy", "proxies", "tldnotcn", "proxydomain"]) {
            return ["GEOSITE,geolocation-!cn,\(cleanTarget)"]
        }
        if matchesAny(["chinadomain", "chinamedia", "chinamax", "china", "cn", "direct", "directdomain"]) {
            return ["GEOSITE,cn,\(cleanTarget)"]
        }
        if matchesAny(["chinacompanyip", "chinaip", "cnip", "chinaipex", "cncidr", "chinaips", "chinaipsv4", "chinaipsv6"]) {
            return ["GEOIP,CN,\(cleanTarget),no-resolve"]
        }
        if matchesAny(["youtube"]) {
            return ["GEOSITE,youtube,\(cleanTarget)"]
        }
        if matchesAny(["google"]) {
            return ["GEOSITE,google,\(cleanTarget)"]
        }
        if matchesAny(["bilibili"]) {
            return ["GEOSITE,bilibili,\(cleanTarget)"]
        }
        if matchesAny(["github"]) {
            return ["GEOSITE,github,\(cleanTarget)"]
        }
        if matchesAny(["twitter", "x"]) {
            return ["GEOSITE,twitter,\(cleanTarget)"]
        }
        if matchesAny(["spotify"]) {
            return ["GEOSITE,spotify,\(cleanTarget)"]
        }
        if matchesAny(["disney", "disneyplus"]) {
            return ["GEOSITE,disney,\(cleanTarget)"]
        }
        if matchesAny(["tiktok"]) {
            return ["GEOSITE,tiktok,\(cleanTarget)"]
        }
        if matchesAny(["unban"]) {
            return [
                "DOMAIN-SUFFIX,alidns.com,\(cleanTarget)",
                "DOMAIN-SUFFIX,doh.pub,\(cleanTarget)",
            ]
        }

        return nil
    }

    private static func optimizeRulesSection(
        _ existingLines: [String]?,
        customRules: [CustomRule] = [],
        remoteRules: [String] = [],
        enableDomesticDirect: Bool = true,
        ruleProviders: [String: RuleProviderDef] = [:],
        stagedRuleProviders: [String: StagedRuleProviderRewrite] = [:],
        expandedOrDroppedProviders: inout Set<String>
    ) -> [String] {
        var rawRules: [String] = []

        func appendParsedRule(_ rawRule: String) {
            let clean = unquote(stripInlineComment(rawRule))
            guard !clean.isEmpty && clean != "-" && clean != "''" && clean != "\"\""
                && !isApplicationRule(clean) else {
                return
            }

            let tokens = clean.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            if tokens.first?.uppercased() == "RULE-SET" {
                let providerName = tokens.count > 1 ? tokens[1] : ""
                let target = tokens.count > 2 ? tokens[2] : ""
                let loweredProviderName = providerName.lowercased()
                let providerDef = ruleProviders[loweredProviderName]

                // File-staged providers (.yaml, .txt, .mrs) are loaded natively by clash-rs
                // without inline expansion caps or classical-behavior limits.
                if stagedRuleProviders[loweredProviderName] != nil {
                    rawRules.append(clean)
                    return
                }

                // Check if this references an existing safe local inline or file provider
                // (domain or ipcidr, non-classical) BEFORE attempting synthesis.
                // That way a user's custom inline provider named e.g. "Apple" is preserved as-is
                // and not overwritten by synthetic ACL4SSR rules.
                if let def = providerDef,
                   (def.type == "inline" || def.type == "file" || def.type.isEmpty),
                   def.behavior != "classical" && !def.rawLines.isEmpty {
                    rawRules.append(clean)
                    return
                }

                if let synthesized = synthesizeRules(forProviderName: providerName, target: target, providerDef: providerDef) {
                    expandedOrDroppedProviders.insert(providerName.lowercased())
                    rawRules.append(contentsOf: synthesized)
                    return
                }

                // Unexpanded / unknown / remote HTTP rule-provider: safely drop RULE-SET
                expandedOrDroppedProviders.insert(providerName.lowercased())
                return
            }

            rawRules.append(clean)
        }

        if let lines = existingLines {
            if let header = lines.first {
                let headerTrimmed = stripInlineComment(header.trimmingCharacters(in: .whitespaces))
                if let (_, headerValue) = parseKeyAndValue(headerTrimmed), !headerValue.isEmpty {
                    for inlineRule in parseFlowList(headerValue) {
                        appendParsedRule(inlineRule)
                    }
                }
            }
            for line in lines.dropFirst() { // Skip "rules:"
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("-") {
                    let ruleContent = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                    appendParsedRule(ruleContent)
                }
            }
        }

        var seenNormalized = Set<String>()
        var newRules: [String] = []

        // 0. Mandatory loopback protection rules at priority #1 (ahead of
        //    application and custom destination rules) so local 127.0.0.0/8,
        //    ::1, and localhost/RFC 6761 traffic never leaks to a proxy node.
        for rule in loopbackProtectionRules {
            let norm = normalizedRuleString(rule)
            if !seenNormalized.contains(norm) {
                newRules.append(rule)
                seenNormalized.insert(norm)
            }
        }

        // 1. User rules: application rules first (they name the app outright,
        //    so they outrank any non-loopback destination rule), then custom
        //    rules in the user's order.
        let orderedCustomRules = customRules.filter { $0.kind == .application }
            + customRules.filter { $0.kind != .application }
        for rule in orderedCustomRules where rule.isEnabled {
            let clashRule = rule.toClashRuleString()
            let norm = normalizedRuleString(clashRule)
            if !seenNormalized.contains(norm) {
                newRules.append(clashRule)
                seenNormalized.insert(norm)
            }
        }

        // 2. High priority remote rule-providers
        for rule in remoteRules {
            let norm = normalizedRuleString(rule)
            if !seenNormalized.contains(norm) {
                newRules.append(rule)
                seenNormalized.insert(norm)
            }
        }

        // 2.5. Explicit non-DIRECT rules in the input YAML (such as user-configured
        //      Domestic & LAN scenario presets from ProfileOverrideCompiler) that target
        //      a matcher covered by highPriorityBypassRules must take precedence over
        //      automatic DIRECT bypasses.
        if enableDomesticDirect {
            let bypassKeys: Set<String> = {
                var keys = Set<String>()
                keys.formUnion(highPriorityBypassRules.compactMap { ruleMatcherKey($0) })
                keys.insert("GEOIP,PRIVATE")
                keys.insert("GEOIP,LAN")
                keys.insert("GEOIP,CN")
                keys.insert("GEOSITE,CN")
                return keys
            }()
            for r in rawRules {
                let norm = normalizedRuleString(r)
                if norm.hasPrefix("MATCH,") || norm == "MATCH" || norm.hasPrefix("FINAL,") || norm == "FINAL" {
                    continue
                }
                guard !seenNormalized.contains(norm),
                      let key = ruleMatcherKey(r),
                      bypassKeys.contains(key),
                      let target = ruleTarget(r),
                      target.caseInsensitiveCompare("DIRECT") != .orderedSame else {
                    continue
                }
                newRules.append(r)
                seenNormalized.insert(norm)
            }
        }

        // 3. High priority domestic / VPN bypass rules
        if enableDomesticDirect {
            for rule in highPriorityBypassRules {
                let norm = normalizedRuleString(rule)
                if !seenNormalized.contains(norm) {
                    newRules.append(rule)
                    seenNormalized.insert(norm)
                }
            }
        }

        var preMatchRules: [String] = []
        var matchRules: [String] = []

        for r in rawRules {
            let norm = normalizedRuleString(r)
            if seenNormalized.contains(norm) {
                continue
            }
            if norm.hasPrefix("MATCH,") || norm == "MATCH" || norm.hasPrefix("FINAL,") || norm == "FINAL" {
                matchRules.append(r)
            } else {
                preMatchRules.append(r)
                seenNormalized.insert(norm)
            }
        }

        newRules.append(contentsOf: preMatchRules)

        if enableDomesticDirect {
            let normFallback = normalizedRuleString(fallbackDirectRule)
            if !seenNormalized.contains(normFallback) {
                newRules.append(fallbackDirectRule)
                seenNormalized.insert(normFallback)
            }
        }

        newRules.append(contentsOf: matchRules)

        if newRules.isEmpty {
            newRules = enableDomesticDirect
                ? (highPriorityBypassRules + [fallbackDirectRule, "MATCH,DIRECT"])
                : (loopbackProtectionRules + ["MATCH,DIRECT"])
        }

        var output: [String] = ["rules:"]
        for r in newRules {
            output.append("  - \(formatYAMLListScalar(r))")
        }
        return output
    }

    private static func ruleMatcherKey(_ rule: String) -> String? {
        let trimmed = rule.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("(") else { return nil }
        let parts = trimmed.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
        guard parts.count >= 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        return "\(parts[0]),\(parts[1])"
    }

    private static func ruleTarget(_ rule: String) -> String? {
        let trimmed = rule.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("(") else { return nil }
        let parts = trimmed.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count >= 3, !parts[2].isEmpty else { return nil }
        return parts[2]
    }

    // MARK: - Utilities

    private static func formatYAMLListScalar(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "''" }
        let leadingUnsafe: Set<Character> = ["[", "{", "*", "&", "!", "|", ">", "%", "@", "`", "'", "\"", "?"]
        let isBareIPv6 = !trimmed.contains("://")
            && !trimmed.contains(",")
            && trimmed.filter({ $0 == ":" }).count >= 2
        let needsQuotes = (trimmed.first.map { leadingUnsafe.contains($0) } ?? false)
            || trimmed.contains("#")
            || trimmed.contains(": ")
            || isBareIPv6
        guard needsQuotes else { return trimmed }
        return "'\(trimmed.replacingOccurrences(of: "'", with: "''"))'"
    }

    private static func formatYAMLMappingKey(_ key: String) -> String {
        let trimmed = key.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "''" }
        if trimmed.contains(":") || trimmed.contains("#") || trimmed.contains(" ")
            || trimmed.hasPrefix("[") || trimmed.hasPrefix("{") || trimmed.hasPrefix("*") {
            return "'\(trimmed.replacingOccurrences(of: "'", with: "''"))'"
        }
        return trimmed
    }

    private static func normalizedRuleString(_ rule: String) -> String {
        rule.filter { !$0.isWhitespace }.uppercased()
    }

    private static func unquote(_ str: String) -> String {
        var s = str.trimmingCharacters(in: .whitespaces)
        if (s.hasPrefix("'") && s.hasSuffix("'")) || (s.hasPrefix("\"") && s.hasSuffix("\"")) {
            s.removeFirst()
            s.removeLast()
        }
        return s.trimmingCharacters(in: .whitespaces)
    }

    private static func stripInlineComment(_ line: String) -> String {
        var inSingleQuote = false
        var inDoubleQuote = false
        var previousWasWhitespace = true
        for idx in line.indices {
            let ch = line[idx]
            if ch == "'" && !inDoubleQuote {
                inSingleQuote.toggle()
            } else if ch == "\"" && !inSingleQuote {
                inDoubleQuote.toggle()
            } else if ch == "#" && !inSingleQuote && !inDoubleQuote && previousWasWhitespace {
                return String(line[..<idx]).trimmingCharacters(in: .whitespaces)
            }
            previousWasWhitespace = ch.isWhitespace
        }
        return line.trimmingCharacters(in: .whitespaces)
    }

    private static func normalizePolicyResolverValues(_ rawValue: String) -> [String] {
        let stripped = stripInlineComment(rawValue)
        if stripped.hasPrefix("[") && stripped.hasSuffix("]") {
            return parseFlowList(stripped)
        }
        let value = unquote(stripped)
        return value.isEmpty ? [] : [value]
    }

    private static func parseKeyAndValue(_ line: String) -> (String, String)? {
        guard let colonIdx = line.firstIndex(of: ":") else { return nil }
        let key = String(line[..<colonIdx]).trimmingCharacters(in: .whitespaces)
        let val = String(line[line.index(after: colonIdx)...]).trimmingCharacters(in: .whitespaces)
        return (key, val)
    }

    private static func parsePolicyLine(_ trimmed: String) -> (String, String)? {
        if trimmed.hasPrefix("'"), let secondQuote = trimmed.dropFirst().firstIndex(of: "'") {
            let key = String(trimmed[...secondQuote])
            let remainder = trimmed[trimmed.index(after: secondQuote)...].trimmingCharacters(in: .whitespaces)
            if remainder.hasPrefix(":") {
                let value = remainder.dropFirst().trimmingCharacters(in: .whitespaces)
                return (key, value)
            }
        } else if trimmed.hasPrefix("\""), let secondQuote = trimmed.dropFirst().firstIndex(of: "\"") {
            let key = String(trimmed[...secondQuote])
            let remainder = trimmed[trimmed.index(after: secondQuote)...].trimmingCharacters(in: .whitespaces)
            if remainder.hasPrefix(":") {
                let value = remainder.dropFirst().trimmingCharacters(in: .whitespaces)
                return (key, value)
            }
        } else if let range = trimmed.range(of: ": ") {
            let key = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let value = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            return (key, value)
        } else if trimmed.hasSuffix(":") {
            let key = String(trimmed.dropLast()).trimmingCharacters(in: .whitespaces)
            return (key, "")
        }
        return nil
    }

    private static func parseFlowList(_ value: String) -> [String] {
        var s = value.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("[") && s.hasSuffix("]") {
            s.removeFirst()
            s.removeLast()
        }
        return splitTopLevelCommas(s).map { unquote($0) }.filter { !$0.isEmpty }
    }

    private static func splitTopLevelCommas(_ value: String) -> [String] {
        var items: [String] = []
        var start = value.startIndex
        var quote: Character?
        var escaped = false
        var squareDepth = 0
        var braceDepth = 0

        for idx in value.indices {
            let ch = value[idx]
            if escaped {
                escaped = false
                continue
            }
            if ch == "\\", quote == "\"" {
                escaped = true
                continue
            }
            if let activeQuote = quote {
                if ch == activeQuote { quote = nil }
                continue
            }
            if ch == "\"" || ch == "'" {
                quote = ch
                continue
            }
            if ch == "[" { squareDepth += 1 }
            if ch == "]" { squareDepth = max(0, squareDepth - 1) }
            if ch == "{" { braceDepth += 1 }
            if ch == "}" { braceDepth = max(0, braceDepth - 1) }
            if ch == ",", squareDepth == 0, braceDepth == 0 {
                items.append(String(value[start..<idx]))
                start = value.index(after: idx)
            }
        }
        items.append(String(value[start...]))
        return items
    }

    private static func parseFlowPolicy(_ value: String) -> [(String, String)] {
        var s = value.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("{") && s.hasSuffix("}") {
            s.removeFirst()
            s.removeLast()
        }
        var results: [(String, String)] = []
        for pair in splitTopLevelCommas(s) {
            let trimmedPair = pair.trimmingCharacters(in: .whitespaces)
            if let (k, v) = parsePolicyLine(trimmedPair) {
                results.append((k, v))
            }
        }
        return results
    }
}
