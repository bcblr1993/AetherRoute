import SwiftUI

/// v4.0 Unified Smoked-Slate Canvas: decorative background themes are retired,
/// so ambient backdrop views compile as zero-allocation no-ops.
struct AetherAtmosphereBackdropView: View {
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    var overrideStyle: AppAtmosphereStyle? = nil
    var isLive: Bool = true
    var isCompact: Bool = false

    init(
        overrideStyle: AppAtmosphereStyle? = nil,
        isLive: Bool = true,
        isCompact: Bool = false,
        controller _: AppAtmosphereController = .shared
    ) {
        self.overrideStyle = overrideStyle
        self.isLive = isLive
        self.isCompact = isCompact
    }

    var body: some View {
        EmptyView()
    }
}

struct AetherAtmosphereGroundView: View {
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    var showForWinter: Bool = true

    init(
        overrideStyle _: AppAtmosphereStyle? = nil,
        isLive _: Bool = true,
        isMenuBar _: Bool = false,
        showForWinter: Bool = true,
        controller _: AppAtmosphereController = .shared
    ) {
        self.showForWinter = showForWinter
    }

    var body: some View {
        EmptyView()
    }
}

struct AetherHeroTopSnowRidgeView: View {
    @Environment(\.aetherMainWindowVisible) private var isMainWindowVisible
    init(
        overrideStyle _: AppAtmosphereStyle? = nil,
        isLive _: Bool = true,
        controller _: AppAtmosphereController = .shared
    ) {}

    var body: some View {
        EmptyView()
    }
}

struct AetherHeroCornerAccentView: View {
    init(
        overrideStyle _: AppAtmosphereStyle? = nil,
        controller _: AppAtmosphereController = .shared
    ) {}

    var body: some View {
        EmptyView()
    }
}
