import Testing
@testable import AetherRouteKit

@Suite("Node region inference")
struct NodeRegionTests {
    @Test(
        "a code that is only part of a word never names a region",
        arguments: [
            "SS-Proxy-AUTO",   // AUTO ⊃ AU
            "NODE-1",          // NODE ⊃ DE
            "Premium PLUS 01", // PLUS ⊃ US
            "Cache Relay",     // CACHE ⊃ CA
            "DEFAULT",         // DE
            "Status Check",    // STATUS ⊃ US
            "Balanced",
            "DIRECT",
            "REJECT",
            "",
        ]
    )
    func partialCodesDoNotMatch(name: String) {
        #expect(NodeRegion.resolve(from: name) == nil)
    }

    @Test(
        "whole-word codes, place names and CJK names resolve",
        arguments: [
            ("HK-01", "HK"),
            ("hk01", "HK"),
            ("sg2 | premium", "SG"),
            ("Hong Kong IPLC", "HK"),
            ("HongKong 02", "HK"),
            ("Tokyo Direct", "JP"),
            ("Singapore Edge", "SG"),
            ("US-Seattle-VLESS", "US"),
            ("USA 01", "US"),
            ("Los Angeles 3", "US"),
            ("GB London", "UK"),
            ("DE Frankfurt", "DE"),
            ("香港 01", "HK"),
            ("日本东京-Hy2", "JP"),
            ("美国洛杉矶", "US"),
            ("法兰克福", "DE"),
            ("澳洲悉尼", "AU"),
            ("Netherlands Amsterdam", "NL"),
            ("瑞士苏黎世", "CH"),
            ("土耳其伊斯坦布尔", "TR"),
            ("马来西亚吉隆坡", "MY"),
            ("印度孟买", "IN"),
            ("意大利米兰", "IT"),
            ("西班牙马德里", "ES"),
            ("俄罗斯莫斯科", "RU"),
            ("巴西圣保罗", "BR"),
            ("阿联酋迪拜", "AE"),
            ("新西兰奥克兰", "NZ"),
            ("澳门 01", "MO"),
            ("中国上海", "CN"),
            ("越南胡志明", "VN"),
            ("泰国曼谷", "TH"),
            ("菲律宾马尼拉", "PH"),
            ("印尼雅加达", "ID"),
        ]
    )
    func namedRegionsResolve(name: String, code: String) {
        #expect(NodeRegion.resolve(from: name)?.code == code)
    }

    @Test(
        "ambiguous English/proxy tokens do not falsely match newly added country codes",
        arguments: [
            "My Server",
            "In Use",
            "No.1",
            "Client ID",
            "PT Download",
            "CN2 GIA",
            "AR-01",
            "IT Office",
            "At Home",
            "Be Fast",
            "CL-01",
            "IEPL 01",
        ]
    )
    func ambiguousProxyTokensDoNotMatchCountryCodes(name: String) {
        #expect(NodeRegion.resolve(from: name) == nil)
    }

    @Test("fromCountryCode normalizes ISO codes and synthesizes flags")
    func fromCountryCodeResolves() {
        #expect(NodeRegion.fromCountryCode("NL") == NodeRegion(code: "NL", flag: "🇳🇱"))
        #expect(NodeRegion.fromCountryCode("gb") == NodeRegion(code: "UK", flag: "🇬🇧"))
        #expect(NodeRegion.fromCountryCode("IS") == NodeRegion(code: "IS", flag: "🇮🇸"))
        #expect(NodeRegion.fromCountryCode("") == nil)
        #expect(NodeRegion.fromCountryCode("123") == nil)
    }

    @Test("a flag written into the name wins over words in it")
    func embeddedFlagWins() {
        #expect(NodeRegion.resolve(from: "🇯🇵 US relay")?.code == "JP")
        #expect(NodeRegion.resolve(from: "🇬🇧 01")?.code == "UK")
        #expect(NodeRegion.resolve(from: "🇬🇧 01")?.flag == "🇬🇧")
    }

    @Test("an embedded flag keeps its own region even outside the catalog")
    func uncataloguedFlag() {
        let region = NodeRegion.resolve(from: "🇳🇱 Amsterdam")
        #expect(region?.code == "NL")
        #expect(region?.flag == "🇳🇱")
        let iceland = NodeRegion.resolve(from: "🇮🇸 Reykjavik")
        #expect(iceland?.code == "IS")
        #expect(iceland?.flag == "🇮🇸")
    }

    @Test("node search matches name, protocol, and resolved region aliases across languages")
    func nodeSearchMatchesAcrossLanguagesAndProtocols() {
        // Empty query always matches
        #expect(NodeRegion.matchesSearch(member: "HK-01", protocolName: "vless", query: "  "))

        // English node matched by Chinese region name or flag or protocol
        #expect(NodeRegion.matchesSearch(member: "HK-01", protocolName: "vless", query: "香港"))
        #expect(NodeRegion.matchesSearch(member: "HK-01", protocolName: "vless", query: "🇭🇰"))
        #expect(NodeRegion.matchesSearch(member: "HK-01", protocolName: "vless", query: "vless"))
        #expect(NodeRegion.matchesSearch(member: "Tokyo Direct", protocolName: "hysteria2", query: "日本"))

        // Chinese node matched by English code or city name
        #expect(NodeRegion.matchesSearch(member: "日本 01", protocolName: "trojan", query: "jp"))
        #expect(NodeRegion.matchesSearch(member: "狮城 BGP", protocolName: "ss", query: "singapore"))

        // Partial word ("AUTO") does not falsely match Australia ("澳洲")
        #expect(!NodeRegion.matchesSearch(member: "SS-Proxy-AUTO", protocolName: "ss", query: "澳洲"))
        #expect(!NodeRegion.matchesSearch(member: "HK-01", protocolName: "vless", query: "新加坡"))
    }

    @Test("filterMembers combines cross-language search and timed-out hiding while preserving selected member")
    func filterMembersCombinesSearchAndTimedOutHiding() {
        let members = ["HK-01", "Tokyo Direct", "日本 02", "SG-Dead"]
        let protocols = [
            "HK-01": "vless",
            "Tokyo Direct": "hysteria2",
            "日本 02": "trojan",
            "SG-Dead": "ss",
        ]
        let timedOut: Set<String> = ["Tokyo Direct", "SG-Dead"]

        // Search by Chinese region "日本" finds both "Tokyo Direct" and "日本 02"
        let jpAll = NodeRegion.filterMembers(
            members,
            protocolByName: protocols,
            query: "日本",
            hideTimedOut: false,
            isTimedOut: { timedOut.contains($0) },
            selectedMember: nil
        )
        #expect(jpAll == ["Tokyo Direct", "日本 02"])

        // Hiding timed-out removes "Tokyo Direct" when not selected
        let jpHealthy = NodeRegion.filterMembers(
            members,
            protocolByName: protocols,
            query: "日本",
            hideTimedOut: true,
            isTimedOut: { timedOut.contains($0) },
            selectedMember: "HK-01"
        )
        #expect(jpHealthy == ["日本 02"])

        // Selected member is preserved even if timed out
        let jpSelectedTimedOut = NodeRegion.filterMembers(
            members,
            protocolByName: protocols,
            query: "日本",
            hideTimedOut: true,
            isTimedOut: { timedOut.contains($0) },
            selectedMember: "Tokyo Direct"
        )
        #expect(jpSelectedTimedOut == ["Tokyo Direct", "日本 02"])
    }

    @Test("filterMembers supports multi-token query across region, protocol, transport, and dialer proxy")
    func filterMembersSupportsMultiTokenAndTransportAndDialer() {
        let members = ["HK-01", "Tokyo Direct", "日本 02", "SG-Edge"]
        let protocols = [
            "HK-01": "vless",
            "Tokyo Direct": "hysteria2",
            "日本 02": "vless",
            "SG-Edge": "trojan",
        ]
        let transports = [
            "HK-01": "ws",
            "日本 02": "grpc",
        ]
        let dialers = [
            "SG-Edge": "HK-01",
        ]

        // Multi-token: Chinese region "日本" + protocol "vless" + transport "grpc"
        let jpGrpc = NodeRegion.filterMembers(
            members,
            protocolByName: protocols,
            transportByName: transports,
            dialerByName: dialers,
            query: "日本 vless grpc",
            hideTimedOut: false,
            isTimedOut: { _ in false },
            selectedMember: nil
        )
        #expect(jpGrpc == ["日本 02"])

        // Search by dialer proxy name
        let dialerMatched = NodeRegion.filterMembers(
            members,
            protocolByName: protocols,
            transportByName: transports,
            dialerByName: dialers,
            query: "SG HK-01",
            hideTimedOut: false,
            isTimedOut: { _ in false },
            selectedMember: nil
        )
        #expect(dialerMatched == ["SG-Edge"])
    }
}
