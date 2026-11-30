import Foundation

/// Source classification used to style profile entries in switcher UIs.
public enum ProfileSwitcherSourceKind: Equatable, Sendable {
    case subscription
    case manualNodes
    case local
}

/// Display model for a single profile entry in a switcher menu or inline drawer.
public struct ProfileSwitcherItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let subtitle: String?
    public let menuTitle: String
    public let sourceKind: ProfileSwitcherSourceKind
    public let isSelected: Bool

    public init(
        id: UUID,
        title: String,
        subtitle: String?,
        menuTitle: String,
        sourceKind: ProfileSwitcherSourceKind,
        isSelected: Bool
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.menuTitle = menuTitle
        self.sourceKind = sourceKind
        self.isSelected = isSelected
    }
}

/// Localized label providers injected from the UI layer.
public struct ProfileSwitcherFormattingLabels: Sendable {
    public let httpsSubscription: String
    public let manualNodes: String
    public let localProfile: String
    public let nodeCount: @Sendable (Int) -> String
    public let shortDate: @Sendable (Date) -> String

    public init(
        httpsSubscription: String,
        manualNodes: String,
        localProfile: String,
        nodeCount: @escaping @Sendable (Int) -> String,
        shortDate: @escaping @Sendable (Date) -> String
    ) {
        self.httpsSubscription = httpsSubscription
        self.manualNodes = manualNodes
        self.localProfile = localProfile
        self.nodeCount = nodeCount
        self.shortDate = shortDate
    }
}

/// Formats managed profiles for switcher menus and inline drawers while guaranteeing
/// distinct labels even when multiple subscriptions share the same name and host.
public enum ProfileSwitcherFormatting {
    private struct Draft {
        let managed: ManagedProfile
        let baseTitle: String
        let primaryQualifier: String
        let sourceKind: ProfileSwitcherSourceKind
        let isSelected: Bool
        var extraTokens: [String] = []

        var fullQualifier: String {
            ([primaryQualifier] + extraTokens).joined(separator: " · ")
        }

        func candidateTitle(isDuplicateName: Bool) -> String {
            guard isDuplicateName else {
                return baseTitle
            }
            return "\(baseTitle) (\(fullQualifier))"
        }
    }

    private static let genericPathSegments: Set<String> = [
        "link", "sub", "subscribe", "subscription", "clash", "v1", "v2", "client", "api", "download",
    ]

    public static func displayItems(
        for profiles: [ManagedProfile],
        activeProfileID: UUID?,
        activeProxyCount: Int?,
        labels: ProfileSwitcherFormattingLabels
    ) -> [ProfileSwitcherItem] {
        var nameCounts: [String: Int] = [:]
        for managed in profiles {
            nameCounts[managed.profile.name, default: 0] += 1
        }
        let duplicateNames = Set(nameCounts.filter { $0.value > 1 }.keys)

        var drafts = profiles.map { managed -> Draft in
            let isSelected = managed.id == activeProfileID
            let sourceKind: ProfileSwitcherSourceKind
            var qualifiers: [String] = []

            if let subscription = managed.profile.subscription {
                sourceKind = .subscription
                if let host = subscription.url.host, !host.isEmpty {
                    qualifiers.append(host)
                } else {
                    qualifiers.append(labels.httpsSubscription)
                }
            } else if let nativeNodes = managed.profile.nativeNodes {
                sourceKind = .manualNodes
                qualifiers.append(labels.manualNodes)
                qualifiers.append(labels.nodeCount(nativeNodes.count))
            } else {
                sourceKind = .local
                qualifiers.append(labels.localProfile)
            }

            if isSelected, let activeProxyCount, sourceKind != .manualNodes {
                qualifiers.append(labels.nodeCount(activeProxyCount))
            }

            return Draft(
                managed: managed,
                baseTitle: managed.profile.name,
                primaryQualifier: qualifiers.joined(separator: " · "),
                sourceKind: sourceKind,
                isSelected: isSelected
            )
        }

        disambiguateDuplicateCandidates(
            drafts: &drafts,
            duplicateNames: duplicateNames,
            labels: labels
        )

        return drafts.map { draft in
            let isDuplicateName = duplicateNames.contains(draft.baseTitle)
            return ProfileSwitcherItem(
                id: draft.managed.id,
                title: draft.baseTitle,
                subtitle: draft.fullQualifier,
                menuTitle: draft.candidateTitle(isDuplicateName: isDuplicateName),
                sourceKind: draft.sourceKind,
                isSelected: draft.isSelected
            )
        }
    }

    private static func disambiguateDuplicateCandidates(
        drafts: inout [Draft],
        duplicateNames: Set<String>,
        labels: ProfileSwitcherFormattingLabels
    ) {
        var buckets = Dictionary(
            grouping: drafts.indices.filter { duplicateNames.contains(drafts[$0].baseTitle) },
            by: { drafts[$0].candidateTitle(isDuplicateName: true) }
        )

        for indices in buckets.values where indices.count > 1 {
            let pathHints = indices.map { secondaryPathHint(for: drafts[$0].managed) }
            let nonEmptyHints = pathHints.compactMap { $0 }
            let hasDistinctPaths = Set(nonEmptyHints).count > 1 && nonEmptyHints.count == indices.count

            if hasDistinctPaths {
                for (offset, idx) in indices.enumerated() {
                    if let hint = pathHints[offset] {
                        drafts[idx].extraTokens.append(hint)
                    }
                }
            } else {
                let dateLabels = indices.map { labels.shortDate(drafts[$0].managed.updatedAt) }
                if Set(dateLabels).count > 1 {
                    for (offset, idx) in indices.enumerated() {
                        drafts[idx].extraTokens.append(dateLabels[offset])
                    }
                }
            }
        }

        // Guarantee strict uniqueness across all menu titles even when host, path, and timestamps match.
        buckets = Dictionary(
            grouping: drafts.indices.filter { duplicateNames.contains(drafts[$0].baseTitle) },
            by: { drafts[$0].candidateTitle(isDuplicateName: true) }
        )

        for indices in buckets.values where indices.count > 1 {
            for (ordinal, idx) in indices.enumerated() {
                drafts[idx].extraTokens.append("#\(ordinal + 1)")
            }
        }
    }

    private static func secondaryPathHint(for managed: ManagedProfile) -> String? {
        guard let url = managed.profile.subscription?.url else {
            return nil
        }
        let segments = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        if let last = segments.last,
           !genericPathSegments.contains(last.lowercased()),
           last.count >= 3 {
            return last.count > 18 ? String(last.prefix(15)) + "…" : last
        }
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let tokenItem = components.queryItems?.first(where: {
               guard let val = $0.value, !val.isEmpty else { return false }
               return ["token", "id", "flag", "sub"].contains($0.name.lowercased())
           }),
           let value = tokenItem.value {
            let trimmed = value.count > 8 ? "\(value.prefix(4))…\(value.suffix(3))" : value
            return "\(tokenItem.name)=\(trimmed)"
        }
        return nil
    }
}
