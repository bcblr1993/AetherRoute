import Foundation
import Testing
@testable import AetherRouteKit

@Suite(.serialized)
struct Wave1AutomationTests {
    @Test
    func cidrValidationAcceptsIPv4AndIPv6AndRejectsMalformedInputs() {
        let validCIDRs = [
            "0.0.0.0/0",
            "10.0.0.0/8",
            "172.16.16.0/20",
            "192.168.50.0/24",
            "192.168.50.1/24",
            "192.168.50.1/32",
            "::/0",
            "2001:db8::/32",
            "fd00:1234:5678::/48",
            "fe80::/64",
            "::1/128",
        ]
        for cidr in validCIDRs {
            #expect(NetworkAutomationRule.isValidCIDR(cidr), "Expected valid CIDR: \(cidr)")
        }

        let invalidCIDRs = [
            "",
            "   ",
            "192.168.50.1",
            "192.168.50.0/",
            "/24",
            "192.168.50.0/33",
            "192.168.50.0/-1",
            "192.168.50.0/+24",
            "192.168.50.0/abc",
            "192.168.50.0/24/1",
            "192.168.50.0 /24",
            "192.168.50.0/ 24",
            "999.168.50.0/24",
            "2001:db8::/129",
            "2001:db8::/-4",
            "2001:db8::%en0/64",
            "not-a-cidr/24",
        ]
        for cidr in invalidCIDRs {
            #expect(!NetworkAutomationRule.isValidCIDR(cidr), "Expected invalid CIDR: \(cidr)")
        }
    }

    @Test
    func cidrMatchingHandlesIPv4IPv6PrefixBoundariesAndCrossFamilyIsolation() {
        // IPv4 boundary prefixes
        #expect(NetworkAutomationRule.matchesCIDR(ip: "192.168.50.42", cidr: "192.168.50.0/24"))
        #expect(NetworkAutomationRule.matchesCIDR(ip: "192.168.50.42", cidr: "192.168.50.1/24"))
        #expect(!NetworkAutomationRule.matchesCIDR(ip: "192.168.51.42", cidr: "192.168.50.0/24"))

        #expect(NetworkAutomationRule.matchesCIDR(ip: "172.16.31.255", cidr: "172.16.16.0/20"))
        #expect(!NetworkAutomationRule.matchesCIDR(ip: "172.16.32.0", cidr: "172.16.16.0/20"))

        #expect(NetworkAutomationRule.matchesCIDR(ip: "10.8.5.1", cidr: "10.8.5.1/32"))
        #expect(!NetworkAutomationRule.matchesCIDR(ip: "10.8.5.2", cidr: "10.8.5.1/32"))

        #expect(NetworkAutomationRule.matchesCIDR(ip: "203.0.113.9", cidr: "0.0.0.0/0"))
        #expect(!NetworkAutomationRule.matchesCIDR(ip: "2001:db8::1", cidr: "0.0.0.0/0"))

        // IPv6 matching including compressed forms
        #expect(NetworkAutomationRule.matchesCIDR(ip: "2001:0db8:0001::5", cidr: "2001:db8::/32"))
        #expect(!NetworkAutomationRule.matchesCIDR(ip: "2001:db9::5", cidr: "2001:db8::/32"))
        #expect(NetworkAutomationRule.matchesCIDR(ip: "fd00:abcd:ef01:2345::9", cidr: "fd00:abcd:ef01::/48"))
        #expect(!NetworkAutomationRule.matchesCIDR(ip: "fd00:abcd:ef02::9", cidr: "fd00:abcd:ef01::/48"))
        #expect(NetworkAutomationRule.matchesCIDR(ip: "::1", cidr: "::1/128"))
        #expect(!NetworkAutomationRule.matchesCIDR(ip: "::2", cidr: "::1/128"))
        #expect(NetworkAutomationRule.matchesCIDR(ip: "2001:db8::1", cidr: "::/0"))
        #expect(!NetworkAutomationRule.matchesCIDR(ip: "192.168.1.1", cidr: "::/0"))
    }

    @Test
    func subnetCIDRRuleValidationAndSnapshotMatching() throws {
        let validRule = try NetworkAutomationRule(
            triggerKind: .gatewaySubnetCIDR,
            matchValue: "  10.20.0.0/16  ",
            action: .setRoutingMode(.direct)
        ).validated()
        #expect(validRule.matchValue == "10.20.0.0/16")

        #expect(throws: AppAutomationPreferencesError.invalidNetworkRule) {
            try NetworkAutomationRule(
                triggerKind: .gatewaySubnetCIDR,
                matchValue: "10.20.0.0/99",
                action: .connect
            ).validated()
        }

        // Matches gatewayAddress
        let gatewayEnv = NetworkEnvironmentSnapshot(
            interfaceName: "en0",
            isEthernet: false,
            wifiSSID: nil,
            gatewayAddress: "10.20.30.1",
            interfaceAddresses: []
        )
        #expect(validRule.matches(gatewayEnv))

        // Matches interfaceAddresses even when gatewayAddress is nil
        let interfaceEnv = NetworkEnvironmentSnapshot(
            interfaceName: "en0",
            isEthernet: false,
            wifiSSID: nil,
            gatewayAddress: nil,
            interfaceAddresses: ["fd00:1::2", "10.20.44.88"]
        )
        #expect(validRule.matches(interfaceEnv))

        // IPv6 interface address match
        let ipv6Rule = try NetworkAutomationRule(
            triggerKind: .gatewaySubnetCIDR,
            matchValue: "fd00:1::/64",
            action: .setEngineMode(.tun)
        ).validated()
        #expect(ipv6Rule.matches(interfaceEnv))

        // Disabled rule never matches
        var disabledRule = validRule
        disabledRule.isEnabled = false
        #expect(!disabledRule.matches(gatewayEnv))
    }

    @Test
    func triggerKindCodableRemainsBackwardCompatible() throws {
        let legacyJSON = """
        {
          "version": 1,
          "isEnabled": true,
          "rules": [
            {
              "id": "11111111-1111-1111-1111-111111111111",
              "isEnabled": true,
              "triggerKind": "gatewayAddress",
              "matchValue": "192.168.1.1",
              "action": { "connect": {} }
            }
          ]
        }
        """
        let decodedLegacy = try JSONDecoder().decode(
            NetworkAutomationPreferences.self,
            from: Data(legacyJSON.utf8)
        )
        #expect(decodedLegacy.rules.count == 1)
        #expect(decodedLegacy.rules[0].triggerKind == .gatewayAddress)

        let cidrRule = try NetworkAutomationRule(
            triggerKind: .gatewaySubnetCIDR,
            matchValue: "192.168.50.0/24",
            action: .setRoutingMode(.rule)
        ).validated()
        let encoded = try JSONEncoder().encode(cidrRule)
        let decoded = try JSONDecoder().decode(NetworkAutomationRule.self, from: encoded)
        #expect(decoded == cidrRule)
    }

    @Test
    func suggestedIPv4SubnetCIDRDerivesFromGatewayOrFirstInterfaceIPv4() {
        let fromGateway = NetworkEnvironmentSnapshot(
            interfaceName: "en0",
            gatewayAddress: "192.168.50.1",
            interfaceAddresses: ["10.0.0.5"]
        )
        #expect(fromGateway.suggestedIPv4SubnetCIDR == "192.168.50.0/24")

        let fromInterfaceFallback = NetworkEnvironmentSnapshot(
            interfaceName: "en0",
            gatewayAddress: nil,
            interfaceAddresses: ["2001:db8::2", "172.20.10.4"]
        )
        #expect(fromInterfaceFallback.suggestedIPv4SubnetCIDR == "172.20.10.0/24")

        let ipv6Only = NetworkEnvironmentSnapshot(
            interfaceName: "en0",
            gatewayAddress: "fe80::1",
            interfaceAddresses: ["2001:db8::2"]
        )
        #expect(ipv6Only.suggestedIPv4SubnetCIDR == nil)

        // Default init retains empty interfaceAddresses
        let minimal = NetworkEnvironmentSnapshot(interfaceName: "en0", isEthernet: true)
        #expect(minimal.interfaceAddresses.isEmpty)
        #expect(minimal.suggestedIPv4SubnetCIDR == nil)
    }

    @Test
    func ruleReorderingUpdatesPriorityAndHandlesEdgeIndices() throws {
        let broad = try NetworkAutomationRule(
            triggerKind: .gatewaySubnetCIDR,
            matchValue: "192.168.0.0/16",
            action: .setRoutingMode(.rule)
        ).validated()
        let specific = try NetworkAutomationRule(
            triggerKind: .gatewaySubnetCIDR,
            matchValue: "192.168.50.0/24",
            action: .setRoutingMode(.direct)
        ).validated()
        let wired = try NetworkAutomationRule(
            triggerKind: .ethernet,
            action: .connect
        ).validated()

        var prefs = try NetworkAutomationPreferences(
            isEnabled: true,
            rules: [broad, specific, wired]
        ).validated()

        let env = NetworkEnvironmentSnapshot(
            interfaceName: "en7",
            isEthernet: true,
            gatewayAddress: "192.168.50.1",
            interfaceAddresses: ["192.168.50.12"]
        )
        #expect(prefs.matchedAction(for: env) == .setRoutingMode(.rule))

        // Move specific rule from index 1 to index 0
        prefs.moveRule(from: 1, to: 0)
        #expect(prefs.rules.map(\.id) == [specific.id, broad.id, wired.id])
        #expect(prefs.matchedAction(for: env) == .setRoutingMode(.direct))

        // Move wired rule up twice using moveRule(id:direction:)
        prefs.moveRule(id: wired.id, direction: .up)
        #expect(prefs.rules.map(\.id) == [specific.id, wired.id, broad.id])
        prefs.moveRule(id: wired.id, direction: .up)
        #expect(prefs.rules.map(\.id) == [wired.id, specific.id, broad.id])
        #expect(prefs.matchedAction(for: env) == .connect)

        // Boundary moves and out-of-bounds indices are safe no-ops
        prefs.moveRule(id: wired.id, direction: .up)
        #expect(prefs.rules.map(\.id) == [wired.id, specific.id, broad.id])
        prefs.moveRule(id: broad.id, direction: .down)
        #expect(prefs.rules.map(\.id) == [wired.id, specific.id, broad.id])
        prefs.moveRule(from: -1, to: 1)
        prefs.moveRule(from: 0, to: 99)
        prefs.moveRule(id: UUID(), direction: .down)
        #expect(prefs.rules.map(\.id) == [wired.id, specific.id, broad.id])

        // Move downward from 0 to 2
        prefs.moveRule(from: 0, to: 2)
        #expect(prefs.rules.map(\.id) == [specific.id, broad.id, wired.id])

        // Move via offset and IndexSet
        prefs.moveRule(id: wired.id, offset: -2)
        #expect(prefs.rules.map(\.id) == [wired.id, specific.id, broad.id])
        prefs.moveRules(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        #expect(prefs.rules.map(\.id) == [specific.id, broad.id, wired.id])
    }
}
