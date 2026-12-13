import Darwin
import Foundation
import Network
import SystemConfiguration

/// Represents an identified physical network interface on the host.
public struct PhysicalUplink: Equatable, Hashable, Sendable, CustomStringConvertible {
    public let name: String
    public let index: Int

    public init(name: String, index: Int) {
        self.name = name
        self.index = index
    }

    public var description: String {
        "\(name) (index \(index))"
    }
}

public struct NetworkEnvironmentSnapshot: Equatable, Sendable {
    public let interfaceName: String
    public let isEthernet: Bool
    public let wifiSSID: String?
    public let gatewayAddress: String?
    public let interfaceAddresses: [String]

    public init(
        interfaceName: String = "",
        isEthernet: Bool = false,
        wifiSSID: String? = nil,
        gatewayAddress: String? = nil,
        interfaceAddresses: [String] = []
    ) {
        self.interfaceName = interfaceName
        self.isEthernet = isEthernet
        self.wifiSSID = wifiSSID
        self.gatewayAddress = gatewayAddress
        self.interfaceAddresses = interfaceAddresses
    }

    public var suggestedIPv4SubnetCIDR: String? {
        if let cidr = Self.ipv4Slash24CIDR(from: gatewayAddress) {
            return cidr
        }
        for address in interfaceAddresses {
            if let cidr = Self.ipv4Slash24CIDR(from: address) {
                return cidr
            }
        }
        return nil
    }

    private static func ipv4Slash24CIDR(from candidate: String?) -> String? {
        guard let raw = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        var addr = in_addr()
        guard raw.withCString({ inet_pton(AF_INET, $0, &addr) }) == 1 else {
            return nil
        }
        var masked = in_addr(s_addr: addr.s_addr & UInt32(0xFFFF_FF00).bigEndian)
        var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        guard inet_ntop(AF_INET, &masked, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else {
            return nil
        }
        let networkString = buffer.withUnsafeBufferPointer { ptr -> String in
            guard let base = ptr.baseAddress else { return "" }
            return String(cString: base)
        }
        guard !networkString.isEmpty else { return nil }
        return "\(networkString)/24"
    }
}

/// Detects, filters and prioritizes physical network uplinks on macOS.
///
/// Ensures virtual interfaces (Docker/OrbStack `feth`, VM bridges, VPN `utun`)
/// are never mistaken for physical egress paths, and dynamically discovers
/// newly attached hardware devices (e.g. USB or Thunderbolt Ethernet) even when
/// sandboxed path monitors fail to emit push updates.
public enum PhysicalUplinkDetector {
    /// Blacklisted virtual, container, or loopback interface prefixes that should never
    /// be treated as the host's physical Internet uplink.
    /// Mirroring the Rust engine's `VIRTUAL_PREFIXES` in `app/net/mod.rs`.
    public static let virtualInterfacePrefixes: [String] = [
        "utun", "bridge", "vmenet", "feth", "awdl", "llw", "ap", "gif", "stf",
        "lo", "anpi",
    ]

    /// Allowed hardware interface prefixes.
    public static let physicalInterfacePrefixes: [String] = [
        "en", "pdp_ip",
    ]

    /// Returns true if the interface name represents an eligible physical hardware interface.
    public static func isEligiblePhysicalInterfaceName(_ name: String) -> Bool {
        let isVirtual = virtualInterfacePrefixes.contains { name.hasPrefix($0) }
        if isVirtual { return false }
        return physicalInterfacePrefixes.contains { name.hasPrefix($0) }
    }

    /// Discovers eligible hardware interfaces currently configured in Darwin libc.
    public static func discoverSystemHardwareInterfaces() -> [PhysicalUplink] {
        guard let ptr = if_nameindex() else { return [] }
        defer { if_freenameindex(ptr) }
        var result: [PhysicalUplink] = []
        var current = ptr
        while current.pointee.if_index != 0 {
            let name = String(cString: current.pointee.if_name)
            let index = Int(current.pointee.if_index)
            if isEligiblePhysicalInterfaceName(name) {
                result.append(PhysicalUplink(name: name, index: index))
            }
            current = current.advanced(by: 1)
        }
        return result
    }

    /// Returns non-link-local, routable IPv4 and IPv6 addresses assigned to the interface.
    public static func physicalAddresses(
        store: SCDynamicStore,
        interfaceName: String
    ) -> [String] {
        ["IPv4", "IPv6"].flatMap { family -> [String] in
            guard let state = SCDynamicStoreCopyValue(
                store,
                "State:/Network/Interface/\(interfaceName)/\(family)" as CFString
            ) as? [String: Any],
                let addresses = state["Addresses"] as? [String] else { return [] }
            return addresses.filter { address in
                !address.hasPrefix("169.254.")
                    && !address.lowercased().hasPrefix("fe80:")
                    && address != "0.0.0.0"
                    && address != "::"
            }
        }
    }

    /// Resolves the current primary physical uplink interface.
    ///
    /// Candidates are evaluated in priority order:
    /// 1. User/System ServiceOrder from `Setup:/Network/Global/IPv4` (macOS Network service priority)
    /// 2. Active interfaces from `cachedPathInterfaces` (from `NWPathMonitor`, if present)
    /// 3. All hardware interfaces discovered via libc `if_nameindex()`
    ///
    /// Selects the first interface with an active physical link and at least one routable IP address.
    public struct UplinkCandidate: Equatable, Sendable {
        public let uplink: PhysicalUplink
        public let explicitLinkActive: Bool?
        public let hasRoutablePhysicalAddresses: Bool
        public let hasConfiguredRouter: Bool

        public init(
            uplink: PhysicalUplink,
            explicitLinkActive: Bool?,
            hasRoutablePhysicalAddresses: Bool,
            hasConfiguredRouter: Bool
        ) {
            self.uplink = uplink
            self.explicitLinkActive = explicitLinkActive
            self.hasRoutablePhysicalAddresses = hasRoutablePhysicalAddresses
            self.hasConfiguredRouter = hasConfiguredRouter
        }
    }

    public static func currentPhysicalUplink(
        store: SCDynamicStore,
        cachedPathInterfaces: [NWInterface] = []
    ) -> PhysicalUplink? {
        var candidateNames: [String] = []
        var nameToIndex: [String: Int] = [:]
        var servicesByInterface: [String: [String]] = [:]

        // 1. Populate all hardware interfaces from if_nameindex
        let allHardware = discoverSystemHardwareInterfaces()
        for iface in allHardware {
            nameToIndex[iface.name] = iface.index
        }

        // 2. Read macOS system ServiceOrder
        if let global = SCDynamicStoreCopyValue(store, "Setup:/Network/Global/IPv4" as CFString) as? [String: Any],
           let serviceOrder = global["ServiceOrder"] as? [String] {
            for serviceID in serviceOrder {
                if let service = SCDynamicStoreCopyValue(store, "Setup:/Network/Service/\(serviceID)/Interface" as CFString) as? [String: Any],
                   let deviceName = service["DeviceName"] as? String,
                   isEligiblePhysicalInterfaceName(deviceName),
                   nameToIndex[deviceName] != nil {
                    servicesByInterface[deviceName, default: []].append(serviceID)
                    if !candidateNames.contains(deviceName) {
                        candidateNames.append(deviceName)
                    }
                }
            }
        }

        // 3. Append cached path interfaces from NWPathMonitor
        for iface in cachedPathInterfaces {
            let name = iface.name
            if isEligiblePhysicalInterfaceName(name),
               nameToIndex[name] != nil,
               !candidateNames.contains(name) {
                candidateNames.append(name)
            }
        }

        // 4. Append any remaining hardware interfaces
        for iface in allHardware {
            if !candidateNames.contains(iface.name) {
                candidateNames.append(iface.name)
            }
        }

        // 5. Evaluate candidates in priority order, preferring active interfaces
        // with both routable IP addresses AND a configured gateway router.
        let candidates: [UplinkCandidate] = candidateNames.compactMap { name in
            guard let index = nameToIndex[name] else { return nil }
            let link = SCDynamicStoreCopyValue(
                store,
                "State:/Network/Interface/\(name)/Link" as CFString
            ) as? [String: Any]
            let explicitActive = link?["Active"] as? Bool
            let addrs = physicalAddresses(store: store, interfaceName: name)
            let hasRouter = hasConfiguredRouter(
                store: store,
                interfaceName: name,
                serviceIDs: servicesByInterface[name] ?? []
            )
            return UplinkCandidate(
                uplink: PhysicalUplink(name: name, index: index),
                explicitLinkActive: explicitActive,
                hasRoutablePhysicalAddresses: !addrs.isEmpty,
                hasConfiguredRouter: hasRouter
            )
        }

        return selectPreferredUplink(from: candidates)
    }

    /// Selects the highest-priority physical uplink candidate:
    /// 1. Explicitly active link + routable IP + configured gateway Router
    /// 2. Explicitly active link + routable IP (fallback when no active NIC has a Router)
    /// 3. Eligible link (`Active != false`) + routable IP + configured gateway Router
    /// 4. Eligible link (`Active != false`) + routable IP
    public static func selectPreferredUplink(
        from candidates: [UplinkCandidate]
    ) -> PhysicalUplink? {
        if let activeWithRouter = candidates.first(where: {
            $0.explicitLinkActive == true
                && $0.hasRoutablePhysicalAddresses
                && $0.hasConfiguredRouter
        }) {
            return activeWithRouter.uplink
        }
        if let active = candidates.first(where: {
            $0.explicitLinkActive == true && $0.hasRoutablePhysicalAddresses
        }) {
            return active.uplink
        }
        if let eligibleWithRouter = candidates.first(where: {
            isCandidateLinkEligible(
                explicitLinkActive: $0.explicitLinkActive,
                hasRoutablePhysicalAddresses: $0.hasRoutablePhysicalAddresses
            ) && $0.hasConfiguredRouter
        }) {
            return eligibleWithRouter.uplink
        }
        return candidates.first(where: {
            isCandidateLinkEligible(
                explicitLinkActive: $0.explicitLinkActive,
                hasRoutablePhysicalAddresses: $0.hasRoutablePhysicalAddresses
            )
        })?.uplink
    }

    private static func hasConfiguredRouter(
        store: SCDynamicStore,
        interfaceName: String,
        serviceIDs: [String]
    ) -> Bool {
        func dictHasNonEmptyRouter(_ key: String) -> Bool {
            guard let dict = SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any],
                  let router = dict["Router"] as? String else {
                return false
            }
            return !router.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        for serviceID in serviceIDs {
            if dictHasNonEmptyRouter("State:/Network/Service/\(serviceID)/IPv4")
                || dictHasNonEmptyRouter("State:/Network/Service/\(serviceID)/IPv6") {
                return true
            }
        }
        return dictHasNonEmptyRouter("State:/Network/Interface/\(interfaceName)/IPv4")
            || dictHasNonEmptyRouter("State:/Network/Interface/\(interfaceName)/IPv6")
    }

    /// Returns whether a candidate interface is eligible when considering its
    /// optional `Link.Active` state and whether it has routable IP addresses.
    public static func isCandidateLinkEligible(
        explicitLinkActive: Bool?,
        hasRoutablePhysicalAddresses: Bool
    ) -> Bool {
        guard hasRoutablePhysicalAddresses else { return false }
        return explicitLinkActive != false
    }

    /// Computes a deterministic identity signature for the current physical uplink state.
    public static func pathSignature(
        store: SCDynamicStore,
        uplink: PhysicalUplink?
    ) -> String {
        guard let uplink else { return "offline" }
        let addresses = physicalAddresses(store: store, interfaceName: uplink.name)
        guard !addresses.isEmpty else { return "offline" }
        return "\(uplink.name):\(uplink.index)|" + addresses.sorted().joined(separator: ",")
    }

    /// Reads the active physical network environment (interface, wired Ethernet vs Wi-Fi,
    /// and router gateway address) from `SCDynamicStore` without requiring Location permissions.
    public static func currentNetworkEnvironment(
        store: SCDynamicStore? = SCDynamicStoreCreate(nil, "AetherRoute.NetworkEnvironment" as CFString, nil, nil),
        wifiSSIDProvider: () -> String? = { nil }
    ) -> NetworkEnvironmentSnapshot? {
        guard let store,
              let uplink = currentPhysicalUplink(store: store) else { return nil }
        let isWifi = isWiFiInterface(uplink.name)
        let gateway = routerAddress(store: store, interfaceName: uplink.name)
        let addresses = physicalAddresses(store: store, interfaceName: uplink.name)
        let ssid = isWifi ? wifiSSIDProvider() : nil
        return NetworkEnvironmentSnapshot(
            interfaceName: uplink.name,
            isEthernet: !isWifi && uplink.name.hasPrefix("en"),
            wifiSSID: ssid,
            gatewayAddress: gateway,
            interfaceAddresses: addresses
        )
    }

    public static func isWiFiInterface(_ bsdName: String) -> Bool {
        guard let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else {
            return false
        }
        for iface in interfaces {
            guard let name = SCNetworkInterfaceGetBSDName(iface) as String?,
                  name == bsdName,
                  let type = SCNetworkInterfaceGetInterfaceType(iface) as String? else {
                continue
            }
            if type == (kSCNetworkInterfaceTypeIEEE80211 as String) {
                return true
            }
        }
        return false
    }

    public static func routerAddress(
        store: SCDynamicStore,
        interfaceName: String
    ) -> String? {
        if let ifaceIPv4 = SCDynamicStoreCopyValue(
            store,
            "State:/Network/Interface/\(interfaceName)/IPv4" as CFString
        ) as? [String: Any],
           let router = ifaceIPv4["Router"] as? String,
           !router.isEmpty {
            return router
        }
        if let globalIPv4 = SCDynamicStoreCopyValue(
            store,
            "State:/Network/Global/IPv4" as CFString
        ) as? [String: Any],
           let router = globalIPv4["Router"] as? String,
           !router.isEmpty {
            return router
        }
        return nil
    }
}
