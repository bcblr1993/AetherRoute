import AetherRouteKit
import SwiftUI

struct ProfileSwitcherMenu: View {
    enum Style {
        case toolbarPill
        case overviewRow
        case menuBarRow
    }

    @EnvironmentObject private var tunnel: TunnelManager
    let style: Style
    var opensMainWindowOnManage = false
    let accessibilityIdentifier: String

    var body: some View {
        switch style {
        case .toolbarPill:
            toolbarPillBody
        case .overviewRow:
            overviewRowBody
        case .menuBarRow:
            menuBarRowBody
        }
    }

    private var toolbarPillBody: some View {
        Menu {
            menuItems
        } label: {
            HStack(spacing: AetherVisual.sCompact) {
                activeIndicatorContent(font: .callout.weight(.medium))
                chevronIndicator
            }
        }
        .menuIndicator(.hidden)
        .aetherButton()
        .fixedSize()
        .help(Text(verbatim: activeHelpText))
        .accessibilityLabel(AppLocalization.string("Profile"))
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private var overviewRowBody: some View {
        OverviewRow(
            symbol: "doc.text.fill",
            tint: AppSection.profiles.tileColor,
            title: AppLocalization.string("Profile")
        ) {
            Menu {
                menuItems
            } label: {
                HStack(spacing: AetherVisual.s2) {
                    activeIndicatorContent(font: .body)
                    chevronIndicator
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize(horizontal: false, vertical: true)
            .help(Text(verbatim: activeHelpText))
            .accessibilityLabel(AppLocalization.string("Profile"))
            .accessibilityIdentifier(accessibilityIdentifier)
        }
    }

    private var menuBarRowBody: some View {
        Menu {
            menuItems
        } label: {
            HStack(spacing: AetherVisual.s2) {
                AetherIconTile(
                    symbol: "doc.text.fill",
                    color: AppSection.profiles.tileColor,
                    size: AetherVisual.rowTileSize
                )
                Text(AppLocalization.string("Profile"))
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: AetherVisual.s2)
                activeIndicatorContent(font: .callout)
                chevronIndicator
            }
            .frame(minHeight: AetherVisual.compactRowHeight)
            .padding(.horizontal, AetherVisual.s3)
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .help(Text(verbatim: activeHelpText))
        .accessibilityLabel(AppLocalization.string("Profile"))
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    @ViewBuilder
    private func activeIndicatorContent(font: Font) -> some View {
        if tunnel.activatingProfileID != nil {
            ProgressView()
                .controlSize(.mini)
            Text(AppLocalization.string("Switching…"))
                .font(font)
                .foregroundStyle(AetherVisual.secondaryText)
                .lineLimit(1)
        } else {
            Image(systemName: activeProfileSymbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AetherReadableTint(color: activeProfileTint))
                .accessibilityHidden(true)
            Text(verbatim: activeProfileTitle)
                .font(font)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private var chevronIndicator: some View {
        Image(systemName: "chevron.up.chevron.down")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(AetherVisual.tertiaryText)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var menuItems: some View {
        let duplicateNames = duplicateProfileNames
        ForEach(tunnel.profiles) { managed in
            let isSelected = managed.id == tunnel.activeProfileID
            let title = menuItemTitle(for: managed, duplicateNames: duplicateNames)
            Button {
                guard !isSelected else { return }
                Task { await tunnel.activateProfile(id: managed.id) }
            } label: {
                if isSelected {
                    Label {
                        Text(verbatim: title)
                    } icon: {
                        Image(systemName: "checkmark")
                    }
                } else {
                    Text(verbatim: title)
                }
            }
            .disabled(!isSelected && (!tunnel.canActivateProfile || tunnel.activatingProfileID != nil))
            .accessibilityIdentifier("\(accessibilityIdentifier)-profile-\(managed.id.uuidString)")
        }

        if !tunnel.profiles.isEmpty {
            Divider()
        }

        Button {
            if opensMainWindowOnManage {
                AppWindowManager.shared.showMainWindow()
            }
            NotificationCenter.default.post(
                name: .aetherRouteNavigateToSection,
                object: AppSection.profiles.rawValue
            )
        } label: {
            Label {
                Text(AppLocalization.string("Manage Profiles…"))
            } icon: {
                Image(systemName: "doc.text.magnifyingglass")
            }
        }
        .accessibilityIdentifier("\(accessibilityIdentifier)-manage-profiles")
    }

    private var activeProfileTitle: String {
        if let active = tunnel.activeProfile {
            return active.name
        }
        return tunnel.profiles.isEmpty
            ? AppLocalization.string("No Profile")
            : AppLocalization.string("Select Profile")
    }

    private var activeHelpText: String {
        if tunnel.activatingProfileID != nil {
            return AppLocalization.string("Switching…")
        }
        return activeProfileTitle
    }

    private var activeProfileSymbol: String {
        guard let active = tunnel.activeProfile else {
            return "doc.text.fill"
        }
        if active.subscription != nil {
            return "link"
        }
        if active.nativeNodes != nil {
            return "point.3.connected.trianglepath.dotted"
        }
        return "doc.text.fill"
    }

    private var activeProfileTint: Color {
        guard let active = tunnel.activeProfile else {
            return AppSection.profiles.tileColor
        }
        if active.subscription != nil {
            return AetherVisual.subscriptionTint
        }
        if active.nativeNodes != nil {
            return AetherVisual.manualNodesTint
        }
        return AetherVisual.localProfileTint
    }

    private var duplicateProfileNames: Set<String> {
        var counts: [String: Int] = [:]
        for managed in tunnel.profiles {
            counts[managed.profile.name, default: 0] += 1
        }
        return Set(counts.filter { $0.value > 1 }.keys)
    }

    private func menuItemTitle(
        for managed: ManagedProfile,
        duplicateNames: Set<String>
    ) -> String {
        let base = managed.profile.name
        guard duplicateNames.contains(base) else {
            return base
        }
        var qualifiers: [String] = []
        if let subscription = managed.profile.subscription {
            if let host = subscription.url.host, !host.isEmpty {
                qualifiers.append(host)
            } else {
                qualifiers.append(AppLocalization.string("HTTPS subscription"))
            }
        } else if let nativeNodes = managed.profile.nativeNodes {
            qualifiers.append(AppLocalization.string("Manual nodes"))
            qualifiers.append(AppLocalization.format("%lld nodes", Int64(nativeNodes.count)))
        } else {
            qualifiers.append(AppLocalization.string("Local profile"))
        }
        if managed.id == tunnel.activeProfileID,
           let count = tunnel.activeProfileSummary?.proxyCount {
            qualifiers.append(AppLocalization.format("%lld nodes", Int64(count)))
        }
        let suffix = qualifiers.joined(separator: " · ")
        return "\(base) (\(suffix))"
    }
}
