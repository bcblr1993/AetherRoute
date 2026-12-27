import XCTest
@testable import AetherRouteKit

final class DomesticRoutingOptimizerTests: XCTestCase {

    func testOptimizeProfileWithoutDNS() throws {
        let input = """
        mode: rule
        log-level: warning
        proxies:
          - name: Sample Proxy
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: Proxy Group
            type: select
            proxies:
              - Sample Proxy
        rules:
          - MATCH,Proxy Group
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)

        XCTAssertTrue(output.contains("dns:"))
        XCTAssertTrue(output.contains("enable: true"))
        XCTAssertTrue(output.contains("enhanced-mode: fake-ip"))
        XCTAssertTrue(output.contains("fake-ip-range: 198.18.0.1/16"))
        XCTAssertTrue(output.contains("223.5.5.5"))
        XCTAssertTrue(output.contains("119.29.29.29"))
        XCTAssertTrue(output.contains("swcdn.apple.com"))
        XCTAssertTrue(output.contains("windowsupdate.com"))
        XCTAssertTrue(output.contains("alicdn.com"))
        XCTAssertTrue(output.contains("DOMAIN-SUFFIX,swcdn.apple.com,DIRECT"))
        XCTAssertTrue(output.contains("GEOIP,CN,DIRECT"))
        XCTAssertTrue(output.contains("MATCH,Proxy Group"))

        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testOptimizeProfileWithDisabledDNS() throws {
        let input = """
        mode: rule
        dns:
          enable: false
        proxies:
          - name: Sample Proxy
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: Proxy Group
            type: select
            proxies:
              - Sample Proxy
        rules:
          - MATCH,Proxy Group
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)

        XCTAssertTrue(output.contains("dns:"))
        XCTAssertTrue(output.contains("enable: true"))
        XCTAssertTrue(output.contains("enhanced-mode: fake-ip"))
        XCTAssertFalse(output.contains("enable: false"))

        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testOptimizeProfilePreservesExistingRulesAndInsertsFallbackBeforeMatch() {
        let input = """
        mode: rule
        proxies:
          - name: Direct Node
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: Final Group
            type: select
            proxies:
              - Direct Node
        rules:
          - DOMAIN-SUFFIX,google.com,Final Group
          - MATCH,Final Group
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)

        XCTAssertTrue(output.contains("DOMAIN-SUFFIX,google.com,Final Group"))
        XCTAssertTrue(output.contains("DOMAIN-SUFFIX,swcdn.apple.com,DIRECT"))
        XCTAssertTrue(output.contains("GEOIP,CN,DIRECT"))

        // Ensure GEOIP,CN,DIRECT appears before MATCH,Final Group
        let geoipRange = output.range(of: "- GEOIP,CN,DIRECT")!
        let matchRange = output.range(of: "- MATCH,Final Group")!
        XCTAssertTrue(geoipRange.lowerBound < matchRange.lowerBound)

        // Ensure DOMAIN-SUFFIX,google.com,Final Group appears before MATCH
        let googleRange = output.range(of: "- DOMAIN-SUFFIX,google.com,Final Group")!
        XCTAssertTrue(googleRange.lowerBound < matchRange.lowerBound)
    }

    func testOptimizationIsIdempotent() {
        let input = """
        mode: rule
        dns:
          enable: true
          enhanced-mode: fake-ip
          nameserver:
            - 114.114.114.114
        proxies:
          - name: Sample Proxy
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: Proxy Group
            type: select
            proxies:
              - Sample Proxy
        rules:
          - DOMAIN-KEYWORD,mycompany,DIRECT
          - MATCH,Proxy Group
        """

        let pass1 = DomesticRoutingOptimizer.optimizedProfile(for: input)
        let pass2 = DomesticRoutingOptimizer.optimizedProfile(for: pass1)

        XCTAssertEqual(pass1, pass2)
    }

    func testOptimizationPreservesProxiesAndProxyGroups() {
        let input = """
        proxies:
          - name: US Proxy 1
            type: vmess
            server: us1.example.com
            port: 443
            uuid: 00000000-0000-0000-0000-000000000001
            alterId: 0
            cipher: auto
          - name: HK Proxy 1
            type: vmess
            server: hk1.example.com
            port: 443
            uuid: 00000000-0000-0000-0000-000000000002
            alterId: 0
            cipher: auto
        proxy-groups:
          - name: Auto Select
            type: url-test
            proxies:
              - US Proxy 1
              - HK Proxy 1
            url: http://cp.cloudflare.com/generate_204
            interval: 300
        rules:
          - MATCH,Auto Select
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)

        XCTAssertTrue(output.contains("US Proxy 1"))
        XCTAssertTrue(output.contains("HK Proxy 1"))
        XCTAssertTrue(output.contains("Auto Select"))
        XCTAssertTrue(output.contains("url: http://cp.cloudflare.com/generate_204"))
        XCTAssertTrue(output.contains("interval: 300"))
    }

    func testOptimizeProfileWithLegacyAliases() throws {
        let input = """
        mode: rule
        mixed-port: 7890
        allow-lan: false
        log-level: info
        ipv6: false
        dns:
          nameserver-policy:
            "+.apple.com": "223.5.5.5"
            "geosite:apple": "223.5.5.5"
        Proxy:
          - name: SS-Proxy
            type: ss
            server: 1.2.3.4
            port: 443
            cipher: chacha20-ietf-poly1305
            password: secret
        Proxy Group:
          - name: SS-Group
            type: select
            proxies:
              - SS-Proxy
        Rule:
          - DOMAIN-SUFFIX,google.com,SS-Group
          - MATCH,SS-Group
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)

        // Must normalize section headers
        XCTAssertTrue(output.contains("proxies:\n  - name: SS-Proxy"))
        XCTAssertTrue(output.contains("proxy-groups:\n  - name: SS-Group"))
        XCTAssertTrue(output.contains("rules:\n"))

        // nameserver-policy must preserve geosite:apple's domestic resolver and pin geosite:cn
        XCTAssertTrue(output.contains("'geosite:apple': 223.5.5.5"))
        XCTAssertTrue(output.contains("'geosite:cn': ['223.5.5.5', '119.29.29.29']"))
        XCTAssertTrue(output.contains("'+.apple.com': 223.5.5.5"))

        // Rules must preserve custom and default rules
        XCTAssertTrue(output.contains("DOMAIN-SUFFIX,google.com,SS-Group"))
        XCTAssertTrue(output.contains("MATCH,SS-Group"))
        XCTAssertTrue(output.contains("GEOIP,CN,DIRECT"))
        XCTAssertTrue(output.contains("DOMAIN-SUFFIX,swcdn.apple.com,DIRECT"))

        // Must pass ProfileImportValidator
        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testDomesticOptimizationToggleState() {
        let original = DomesticRoutingOptimizer.isEnabled
        defer { DomesticRoutingOptimizer.setEnabled(original) }

        DomesticRoutingOptimizer.setEnabled(false)
        XCTAssertFalse(DomesticRoutingOptimizer.isEnabled)

        DomesticRoutingOptimizer.setEnabled(true)
        XCTAssertTrue(DomesticRoutingOptimizer.isEnabled)
    }

    func testOptimizeEmptyAndWhitespaceYAML() {
        XCTAssertEqual(DomesticRoutingOptimizer.optimizedProfile(for: ""), "")
        XCTAssertEqual(DomesticRoutingOptimizer.optimizedProfile(for: "   \n\n  \t  "), "   \n\n  \t  ")
    }

    func testOptimizeRulesWithInlineCommentsAndEmptyTokens() throws {
        let input = """
        mode: rule
        proxies:
          - name: S1
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: G1
            type: select
            proxies:
              - S1
        rules:
          - DOMAIN-SUFFIX,github.com,G1 # GitHub traffic
          - -
          - ''
          - ""
          - MATCH,G1 # Default route
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)
        XCTAssertTrue(output.contains("DOMAIN-SUFFIX,github.com,G1"))
        XCTAssertTrue(output.contains("MATCH,G1"))
        XCTAssertFalse(output.contains("# GitHub traffic"))
        XCTAssertFalse(output.contains("  - -"))
        XCTAssertFalse(output.contains("  - ''"))

        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testOptimizeProfileStripsInlineCommentsInDNSListsAndNormalizesPolicyArrays() throws {
        let input = """
        mode: rule
        dns:
          enable: true
          enhanced-mode: fake-ip
          nameserver:
            - 223.5.5.5 # 阿里DNS
            - 'https://dns.alidns.com/dns-query' # DoH
          fallback:
            - 8.8.8.8 # Google DNS
          fake-ip-filter:
            - '*.lan' # 局域网域名
            - '+.msftconnecttest.com' # Windows 连通性检查
          nameserver-policy:
            '+.internal.corp': [223.5.5.5, 119.29.29.29]
            'geosite:cn': [223.5.5.5, 119.29.29.29]
        proxies:
          - name: S1
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: G1
            type: select
            proxies:
              - S1
        rules:
          - MATCH,G1
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)
        XCTAssertFalse(output.contains("# 阿里DNS"))
        XCTAssertFalse(output.contains("# 局域网域名"))
        XCTAssertFalse(output.contains("''*.lan'"))
        XCTAssertTrue(output.contains("- '*.lan'"))
        XCTAssertTrue(output.contains("'+.internal.corp': ['223.5.5.5', '119.29.29.29']"))
        XCTAssertTrue(output.contains("'geosite:cn': ['223.5.5.5', '119.29.29.29']"))

        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testOptimizeProfileKeepsEveryResolverInBlockStyleNameserverPolicy() throws {
        let input = """
        mode: rule
        dns:
          enable: true
          nameserver:
          - https://doh.pub/dns-query
          nameserver-policy:
            '+.internal.corp':
              - 223.5.5.5 # 阿里
              - https://dns.alidns.com/dns-query#DIRECT
            '+.single.corp': 119.29.29.29
        proxies:
          - name: S1
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: G1
            type: select
            proxies:
              - S1
        rules:
          - MATCH,G1
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)

        XCTAssertTrue(output.contains(
            "'+.internal.corp': ['223.5.5.5', 'https://dns.alidns.com/dns-query#DIRECT']"
        ))
        XCTAssertTrue(output.contains("'+.single.corp': 119.29.29.29"))
        // An indentless list item must stay a nameserver, not become a key.
        XCTAssertTrue(output.contains("- https://doh.pub/dns-query"))
        XCTAssertFalse(output.contains("# 阿里"))

        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testOptimizeProfileInjectsWeChatAndTencentDomesticDNSAndDirectRules() throws {
        let input = """
        mode: rule
        dns:
          enable: true
          nameserver:
            - 8.8.8.8
          nameserver-policy:
            '+.qq.com': 8.8.8.8
            '+.weixin.com': 1.1.1.1
        proxies:
          - name: S1
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: G1
            type: select
            proxies:
              - S1
        rules:
          - MATCH,G1
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)

        // Tencent / WeChat domains must be pinned to domestic DNS in nameserver-policy
        XCTAssertTrue(output.contains("'+.qq.com': 119.29.29.29"))
        XCTAssertTrue(output.contains("'+.weixin.com': 119.29.29.29"))
        XCTAssertTrue(output.contains("'+.wechat.com': 119.29.29.29"))
        XCTAssertTrue(output.contains("'+.tencent.com': 119.29.29.29"))
        XCTAssertTrue(output.contains("'+.qcloud.com': 119.29.29.29"))
        XCTAssertFalse(output.contains("'+.qq.com': 8.8.8.8"))
        XCTAssertFalse(output.contains("'+.weixin.com': 1.1.1.1"))

        // Fake-IP filter and high-priority bypass rules must cover WeChat mini-program, bridge, and payment domains
        XCTAssertTrue(output.contains("- '*.servicewechat.com'"))
        XCTAssertTrue(output.contains("- '*.weixinbridge.com'"))
        XCTAssertTrue(output.contains("- '*.tenpay.com'"))
        XCTAssertTrue(output.contains("- DOMAIN-SUFFIX,servicewechat.com,DIRECT"))
        XCTAssertTrue(output.contains("- DOMAIN-SUFFIX,weixinbridge.com,DIRECT"))
        XCTAssertTrue(output.contains("- DOMAIN-SUFFIX,tenpay.com,DIRECT"))

        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testLoopbackProtectionRulesPrecedeCustomApplicationRulesAndIncludeRFC6761FakeIPFilters() throws {
        let input = """
        mode: rule
        dns:
          enable: true
          enhanced-mode: fake-ip
          nameserver:
            - 223.5.5.5
        proxies:
          - name: S1
            type: socks5
            server: 198.51.100.10
            port: 1080
        proxy-groups:
          - name: G1
            type: select
            proxies:
              - S1
        rules:
          - MATCH,G1
        """

        let appRule = CustomRule(
            kind: .application,
            value: "com.openai.chat;/Applications/ChatGPT.app",
            target: .proxy("G1")
        )
        let appRuleString = appRule.toClashRuleString()
        let output = DomesticRoutingOptimizer.optimizedProfile(
            for: input,
            customRules: [appRule]
        )

        XCTAssertTrue(output.contains("- '+.localhost'"))
        XCTAssertTrue(output.contains("- '+.local'"))

        let expectedLoopbackRules = [
            "- DOMAIN,localhost,DIRECT",
            "- DOMAIN-SUFFIX,localhost,DIRECT",
            "- IP-CIDR,127.0.0.0/8,DIRECT,no-resolve",
            "- IP-CIDR6,::1/128,DIRECT,no-resolve",
        ]
        let appRuleRange = try XCTUnwrap(output.range(of: "- \(appRuleString)"))
        for loopbackRule in expectedLoopbackRules {
            let loopbackRange = try XCTUnwrap(
                output.range(of: loopbackRule),
                "Missing mandatory loopback rule \(loopbackRule)"
            )
            XCTAssertLessThan(
                loopbackRange.lowerBound,
                appRuleRange.lowerBound,
                "Loopback protection rule \(loopbackRule) must precede custom application rule \(appRuleString)"
            )
        }

        let disabledDomesticWithAppOutput = DomesticRoutingOptimizer.optimizedProfile(
            for: input,
            customRules: [appRule],
            enableDomesticDirect: false
        )
        XCTAssertNoThrow(try ProviderLaunchSnapshot(
            profileYAML: disabledDomesticWithAppOutput,
            routingMode: .rule,
            bypassPolicy: .empty,
            dnsPolicy: .inherited,
            proxySelections: [:],
            routingResources: [:]
        ))

        let disabledDomesticOutput = DomesticRoutingOptimizer.optimizedProfile(
            for: input,
            enableDomesticDirect: false
        )
        for loopbackRule in expectedLoopbackRules {
            XCTAssertTrue(
                disabledDomesticOutput.contains(loopbackRule),
                "Loopback rule \(loopbackRule) must still be injected when enableDomesticDirect is false"
            )
        }
        try ProfileImportValidator.validate(data: Data(disabledDomesticOutput.utf8))
    }

    func testOptimizeProfileExpandsACL4SSRRuleSetsAndStripsRuleProviders() throws {
        let input = """
        mode: rule
        proxies:
          - name: "HK-01"
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: "Proxy"
            type: select
            proxies: [HK-01, DIRECT]
          - name: "MicrosoftGroup"
            type: select
            proxies: [DIRECT, Proxy]
          - name: "AppleGroup"
            type: select
            proxies: [DIRECT, Proxy]
          - name: "TelegramGroup"
            type: select
            proxies: [Proxy, DIRECT]
          - name: "AdsGroup"
            type: select
            proxies: [REJECT, DIRECT]
        rule-providers:
          Microsoft:
            type: http
            behavior: classical
            url: "https://raw.githubusercontent.com/ACL4SSR/ACL4SSR/master/Clash/Microsoft.list"
            path: ./ruleset/Microsoft.yaml
            format: text
          Apple:
            type: http
            behavior: classical
            url: "https://raw.githubusercontent.com/ACL4SSR/ACL4SSR/master/Clash/Apple.list"
            path: ./ruleset/Apple.yaml
            format: text
          Telegram:
            type: http
            behavior: classical
            url: "https://raw.githubusercontent.com/ACL4SSR/ACL4SSR/master/Clash/Telegram.list"
            path: ./ruleset/Telegram.yaml
            format: text
          BanAD:
            type: http
            behavior: classical
            url: "https://raw.githubusercontent.com/ACL4SSR/ACL4SSR/master/Clash/BanAD.list"
            path: ./ruleset/BanAD.yaml
            format: text
          LocalAreaNetwork:
            type: http
            behavior: classical
            url: "https://raw.githubusercontent.com/ACL4SSR/ACL4SSR/master/Clash/LocalAreaNetwork.list"
            path: ./ruleset/LocalAreaNetwork.yaml
            format: text
        rules:
          - 'RULE-SET,LocalAreaNetwork,DIRECT'
          - 'RULE-SET,BanAD,AdsGroup'
          - 'RULE-SET,Microsoft,MicrosoftGroup'
          - 'RULE-SET,Apple,AppleGroup'
          - 'RULE-SET,Telegram,TelegramGroup'
          - 'RULE-SET,UnknownProvider,Proxy'
          - 'MATCH,Proxy'
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)
        XCTAssertFalse(output.contains("rule-providers:"), "rule-providers section must be stripped from runtime profile")
        XCTAssertFalse(output.contains("RULE-SET,"), "RULE-SET lines must be expanded or dropped")
        XCTAssertTrue(output.contains("- GEOSITE,microsoft,MicrosoftGroup"))
        XCTAssertTrue(output.contains("- GEOSITE,apple,AppleGroup"))
        XCTAssertTrue(output.contains("- GEOSITE,telegram,TelegramGroup"))
        XCTAssertTrue(output.contains("- GEOSITE,category-ads-all,AdsGroup"))
        XCTAssertTrue(output.contains("- IP-CIDR,192.168.0.0/16,DIRECT,no-resolve"))
        XCTAssertTrue(output.contains("- MATCH,Proxy"))
        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testOptimizeProfilePreservesCustomInlineAndFileRuleProvidersAndExpandsLoyalsoldierRuleSets() throws {
        let input = """
        mode: rule
        proxies:
          - name: "HK-01"
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: "Proxy"
            type: select
            proxies: [HK-01, DIRECT]
          - name: "AIGroup"
            type: select
            proxies: [Proxy, DIRECT]
        rule-providers:
          custom-inline:
            type: inline
            behavior: domain
            payload:
              - 'custom-internal.corp'
              - 'dashboard.local'
          gemini:
            type: http
            behavior: classical
            url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/gemini.txt"
            path: ./ruleset/gemini.yaml
            format: text
          tldnotcn:
            type: http
            behavior: classical
            url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/tld-not-cn.txt"
            path: ./ruleset/tldnotcn.yaml
            format: text
          cncidr:
            type: http
            behavior: classical
            url: "https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/cncidr.txt"
            path: ./ruleset/cncidr.yaml
            format: text
        rules:
          - 'RULE-SET,custom-inline,DIRECT'
          - 'RULE-SET,gemini,AIGroup'
          - 'RULE-SET,tldnotcn,Proxy'
          - 'RULE-SET,cncidr,DIRECT,no-resolve'
          - 'MATCH,Proxy'
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)
        // custom-inline must be preserved!
        XCTAssertTrue(output.contains("rule-providers:"), "Safe inline rule-provider must be preserved")
        XCTAssertTrue(output.contains("custom-inline:"), "custom-inline provider must be preserved")
        XCTAssertTrue(output.contains("type: inline"), "type: inline must be preserved")
        XCTAssertTrue(output.contains("behavior: domain"), "behavior: domain must be preserved")
        XCTAssertTrue(output.contains("- 'custom-internal.corp'"), "payload items must be preserved")
        XCTAssertTrue(output.contains("- RULE-SET,custom-inline,DIRECT"), "RULE-SET for custom-inline must be preserved")

        // Loyalsoldier HTTP providers must be expanded and stripped from rule-providers:
        XCTAssertFalse(output.contains("gemini:"), "HTTP provider gemini must be stripped")
        XCTAssertFalse(output.contains("tldnotcn:"), "HTTP provider tldnotcn must be stripped")
        XCTAssertFalse(output.contains("cncidr:"), "HTTP provider cncidr must be stripped")

        // Expansions:
        XCTAssertTrue(output.contains("- GEOSITE,google-gemini,AIGroup"))
        XCTAssertTrue(output.contains("- GEOSITE,geolocation-!cn,Proxy"))
        XCTAssertTrue(output.contains("- GEOIP,CN,DIRECT,no-resolve"))
        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testOptimizeProfileCustomInlineNamedAppleIsNotOverwrittenBySyntheticRules() throws {
        let input = """
        mode: rule
        proxies:
          - name: "HK-01"
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: "Proxy"
            type: select
            proxies: [HK-01, DIRECT]
        rule-providers:
          apple:
            type: inline
            behavior: domain
            payload:
              - 'custom-apple.example.org'
        rules:
          - 'RULE-SET,apple,Proxy'
          - 'MATCH,Proxy'
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)
        XCTAssertTrue(output.contains("apple:"), "Custom inline provider named apple must be preserved")
        XCTAssertTrue(output.contains("- 'custom-apple.example.org'"), "Payload must be preserved")
        XCTAssertTrue(output.contains("- RULE-SET,apple,Proxy"), "RULE-SET for custom inline provider must be preserved")
        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testOptimizeDNSPreservesBlockListDefaultAndProxyServerNameserversWithArbitraryIndentation() throws {
        let input = """
        mode: rule
        dns:
            enable: true
            ipv6: true
            default-nameserver:
                - 223.5.5.5 # primary
                - 119.29.29.29
            proxy-server-nameserver:
                - https://doh.pub/dns-query
            nameserver:
                - 114.114.114.114
            fallback:
                - 1.0.0.1
            fake-ip-filter:
                - '+.corp.internal'
            nameserver-policy:
                '+.dev.internal':
                    - 10.0.0.1
                    - 10.0.0.2
        proxies:
          - name: S1
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: G1
            type: select
            proxies: [S1]
        rules:
          - MATCH,G1
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)

        XCTAssertTrue(output.contains("ipv6: true"))
        XCTAssertTrue(output.contains("default-nameserver:\n    - 223.5.5.5\n    - 119.29.29.29"), "Block-list default-nameserver must be preserved:\n\(output)")
        XCTAssertTrue(output.contains("proxy-server-nameserver:\n    - https://doh.pub/dns-query"), "Block-list proxy-server-nameserver must be preserved:\n\(output)")
        XCTAssertTrue(output.contains("- 114.114.114.114"))
        XCTAssertTrue(output.contains("- 1.0.0.1"))
        XCTAssertTrue(output.contains("- '+.corp.internal'"))
        XCTAssertTrue(output.contains("'+.dev.internal': ['10.0.0.1', '10.0.0.2']"))
        XCTAssertEqual(DomesticRoutingOptimizer.optimizedProfile(for: output), output, "Optimization must remain idempotent")
        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testOptimizeRulesParsesInlineFlowStyleAndInsertsGeoIPBeforeFinal() throws {
        let input = """
        mode: rule
        proxies:
          - name: S1
            type: socks5
            server: 127.0.0.1
            port: 1080
        proxy-groups:
          - name: PROXY
            type: select
            proxies: [S1]
        rules: ["DOMAIN,a.com,PROXY", "FINAL,PROXY"]
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)

        XCTAssertTrue(output.contains("- DOMAIN,a.com,PROXY"), "Inline flow-style rule must be preserved:\n\(output)")
        XCTAssertTrue(output.contains("- FINAL,PROXY"), "Inline flow-style FINAL rule must be preserved:\n\(output)")
        let domainRange = try XCTUnwrap(output.range(of: "- DOMAIN,a.com,PROXY"))
        let geoipRange = try XCTUnwrap(output.range(of: "- GEOIP,CN,DIRECT"))
        let finalRange = try XCTUnwrap(output.range(of: "- FINAL,PROXY"))
        XCTAssertLessThan(domainRange.lowerBound, geoipRange.lowerBound)
        XCTAssertLessThan(geoipRange.lowerBound, finalRange.lowerBound, "GEOIP,CN,DIRECT must be inserted BEFORE FINAL,PROXY")
        try ProfileImportValidator.validate(data: Data(output.utf8))
    }

    func testOptimizeProfilePinsGeoSiteCNAndAppleNameserverPoliciesAndDomesticDNSIPs() throws {
        let minimalInput = """
        mode: rule
        proxies:
          - {name: S1, type: socks5, server: 127.0.0.1, port: 1080}
        proxy-groups:
          - {name: G1, type: select, proxies: [S1]}
        rules:
          - MATCH,G1
        """

        let defaultOptimized = DomesticRoutingOptimizer.optimizedProfile(for: minimalInput)
        XCTAssertTrue(defaultOptimized.contains("'geosite:cn': ['223.5.5.5', '119.29.29.29']"))
        XCTAssertTrue(defaultOptimized.contains("'geosite:apple': ['223.5.5.5', '119.29.29.29']"))
        XCTAssertTrue(defaultOptimized.contains("- IP-CIDR,223.5.5.5/32,DIRECT,no-resolve"))
        XCTAssertTrue(defaultOptimized.contains("- IP-CIDR,223.6.6.6/32,DIRECT,no-resolve"))
        XCTAssertTrue(defaultOptimized.contains("- IP-CIDR,119.29.29.29/32,DIRECT,no-resolve"))
        XCTAssertTrue(defaultOptimized.contains("- IP-CIDR,114.114.114.114/32,DIRECT,no-resolve"))
        XCTAssertEqual(
            DomesticRoutingOptimizer.optimizedProfile(for: defaultOptimized),
            defaultOptimized,
            "defaultDNSBlock + optimizeDNSSection must be 100% idempotent"
        )
        try ProfileImportValidator.validate(data: Data(defaultOptimized.utf8))

        let foreignPlaintextPolicyInput = """
        mode: rule
        dns:
          enable: true
          nameserver-policy:
            'geosite:cn': 8.8.8.8
            'geosite:apple': https://dns.alidns.com/dns-query
        proxies:
          - {name: S1, type: socks5, server: 127.0.0.1, port: 1080}
        proxy-groups:
          - {name: G1, type: select, proxies: [S1]}
        rules:
          - MATCH,G1
        """

        let customOptimized = DomesticRoutingOptimizer.optimizedProfile(for: foreignPlaintextPolicyInput)
        XCTAssertTrue(customOptimized.contains("'geosite:cn': ['223.5.5.5', '119.29.29.29']"))
        XCTAssertFalse(customOptimized.contains("'geosite:cn': 8.8.8.8"))
        XCTAssertTrue(customOptimized.contains("'geosite:apple': https://dns.alidns.com/dns-query"))
        XCTAssertEqual(
            DomesticRoutingOptimizer.optimizedProfile(for: customOptimized),
            customOptimized
        )
        try ProfileImportValidator.validate(data: Data(customOptimized.utf8))
    }

    func testOptimizeDNSInjectsDomesticProxyServerNameserverWhenAbsentAndPreservesExplicit() throws {
        // Case 1: Minimal profile without dns: section must emit domestic proxy-server-nameserver
        let minimalInput = """
        mode: rule
        proxies:
          - {name: S1, type: vless, server: node.example.com, port: 443, uuid: 00000000-0000-0000-0000-000000000000}
        proxy-groups:
          - {name: G1, type: select, proxies: [S1]}
        rules:
          - MATCH,G1
        """
        let defaultOptimized = DomesticRoutingOptimizer.optimizedProfile(for: minimalInput)
        XCTAssertTrue(
            defaultOptimized.contains("proxy-server-nameserver:\n    - 223.5.5.5\n    - 119.29.29.29"),
            "defaultDNSBlock must inject domestic proxy-server-nameserver:\n\(defaultOptimized)"
        )
        XCTAssertEqual(
            DomesticRoutingOptimizer.optimizedProfile(for: defaultOptimized),
            defaultOptimized,
            "Optimization with default proxy-server-nameserver must be idempotent"
        )
        try ProfileImportValidator.validate(data: Data(defaultOptimized.utf8))

        // Case 2: Profile with IP-only dns and overseas fallback but no proxy-server-nameserver
        let overseasFallbackInput = """
        mode: rule
        dns:
          enable: true
          nameserver:
            - 223.5.5.5
          fallback:
            - tls://8.8.8.8:853
        proxies:
          - {name: S1, type: vless, server: node.example.com, port: 443, uuid: 00000000-0000-0000-0000-000000000000}
        proxy-groups:
          - {name: G1, type: select, proxies: [S1]}
        rules:
          - MATCH,G1
        """
        let fallbackOptimized = DomesticRoutingOptimizer.optimizedProfile(for: overseasFallbackInput)
        XCTAssertTrue(
            fallbackOptimized.contains("fallback:\n    - tls://8.8.8.8:853"),
            "Existing fallback must be preserved:\n\(fallbackOptimized)"
        )
        XCTAssertTrue(
            fallbackOptimized.contains("proxy-server-nameserver:\n    - 223.5.5.5\n    - 119.29.29.29"),
            "optimizeDNSSection must inject domestic proxy-server-nameserver when missing:\n\(fallbackOptimized)"
        )
        XCTAssertEqual(
            DomesticRoutingOptimizer.optimizedProfile(for: fallbackOptimized),
            fallbackOptimized,
            "Optimization with injected proxy-server-nameserver must be idempotent"
        )
        try ProfileImportValidator.validate(data: Data(fallbackOptimized.utf8))

        // Case 3: Profile with explicit proxy-server-nameserver must preserve it verbatim
        let explicitInput = """
        mode: rule
        dns:
          enable: true
          nameserver:
            - 223.5.5.5
          proxy-server-nameserver:
            - 114.114.114.114
        proxies:
          - {name: S1, type: vless, server: node.example.com, port: 443, uuid: 00000000-0000-0000-0000-000000000000}
        proxy-groups:
          - {name: G1, type: select, proxies: [S1]}
        rules:
          - MATCH,G1
        """
        let explicitOptimized = DomesticRoutingOptimizer.optimizedProfile(for: explicitInput)
        XCTAssertTrue(
            explicitOptimized.contains("proxy-server-nameserver:\n    - 114.114.114.114"),
            "Explicit proxy-server-nameserver must be preserved verbatim:\n\(explicitOptimized)"
        )
        XCTAssertFalse(
            explicitOptimized.contains("proxy-server-nameserver:\n    - 223.5.5.5"),
            "Explicit proxy-server-nameserver must not be overwritten:\n\(explicitOptimized)"
        )
        try ProfileImportValidator.validate(data: Data(explicitOptimized.utf8))
    }

    func testOptimizeProfileProtectsDevContainerHostsAndMainstreamChinaWorkApps() throws {
        let input = """
        mode: rule
        proxies:
          - {name: S1, type: vless, server: node.example.com, port: 443, uuid: 00000000-0000-0000-0000-000000000000}
        proxy-groups:
          - {name: G1, type: select, proxies: [S1]}
        rules:
          - MATCH,G1
        """

        let output = DomesticRoutingOptimizer.optimizedProfile(for: input)

        // Rules (DIRECT) for Docker/OrbStack local container hosts and mainstream China work apps
        let expectedDirectRules = [
            "DOMAIN,host.docker.internal,DIRECT",
            "DOMAIN,gateway.docker.internal,DIRECT",
            "DOMAIN,kubernetes.docker.internal,DIRECT",
            "DOMAIN-SUFFIX,docker.internal,DIRECT",
            "DOMAIN-SUFFIX,orb.local,DIRECT",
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
        ]
        for rule in expectedDirectRules {
            XCTAssertTrue(output.contains("- \(rule)"), "Missing DIRECT rule: \(rule)")
        }

        // fake-ip-filter entries preventing TUN Fake-IP hijack of multi-label subdomains & container hosts
        let expectedFakeIPFilters = [
            "host.docker.internal",
            "gateway.docker.internal",
            "kubernetes.docker.internal",
            "*.docker.internal",
            "+.docker.internal",
            "*.orb.local",
            "+.orb.local",
            "+.qq.com",
            "work.weixin.qq.com",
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
        ]
        for pattern in expectedFakeIPFilters {
            XCTAssertTrue(output.contains("- '\(pattern)'") || output.contains("- \(pattern)"), "Missing fake-ip-filter: \(pattern)")
        }

        // Domestic nameserver-policy mappings
        let expectedPolicies = [
            "'+.feishu.cn'",
            "'+.larkoffice.com'",
            "'+.dingtalk.com'",
            "'+.wps.cn'",
            "'+.kdocs.cn'",
            "'+.xiaohongshu.com'",
        ]
        for policy in expectedPolicies {
            XCTAssertTrue(output.contains("\(policy):"), "Missing nameserver-policy: \(policy)")
        }

        // Ensure idempotence and valid YAML
        XCTAssertEqual(DomesticRoutingOptimizer.optimizedProfile(for: output), output)
        try ProfileImportValidator.validate(data: Data(output.utf8))
    }
}
