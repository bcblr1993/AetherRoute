from pathlib import Path
import unittest

app = Path("Sources/AetherRouteApp")
menu = (app / "AetherRouteApp.swift").read_text()
overview = (app / "ContentView.swift").read_text()


class Controls(unittest.TestCase):
    def test_compact_default(self):
        self.assertTrue('var showsMenuDetails = false' in menu)
        self.assertFalse('AetherLivePulseBarsLeaf(' in menu or 'AetherLiveThroughputGaugeLeaf(' in menu)
        self.assertLess(menu.index("if showsMenuDetails {"), menu.index("MenuMemoryFooter("))

    def test_overview(self):
        body = overview.split("private struct OverviewView: View")[1]
        self.assertLess(body.index("controlsSection"), body.index("TrafficHeroReadoutsBar("))
        self.assertTrue("if showsNetworkDetails {" in body)
        self.assertFalse('AetherSynchronizedPulseBars(' in body or 'AetherLiveThroughputGaugeLeaf(' in body)

    def test_truncated_sample(self):
        view = (app / "CloseAllConfirmation.swift").read_text()
        self.assertTrue("max(tunnel.telemetry.totalActiveConnections, tunnel.telemetry.connections.count)" in view)

    def test_compact_duration_and_no_placeholder_exit(self):
        subtitle = menu.split("private var headerSubtitle: some View")[1].split("private var isTransitioningSubtitleState")[0]
        self.assertNotIn("Connected for", subtitle)
        self.assertIn("AppLocalization.duration", subtitle)
        instrument = (app / "AetherInstrumentGraphics.swift").read_text()
        self.assertNotIn('"EXIT"', instrument)
        self.assertIn('AppLocalization.string("Not checked yet")', instrument)

    def test_close(self):
        for text in (menu, overview, (app / "ConnectionsPageView.swift").read_text()):
            self.assertTrue(".confirmClosingConnections(" in text)
        self.assertFalse("tunnel.closeConnections(.all)" in (app / "CommandPaletteView.swift").read_text())
        self.assertTrue("func closeConnectionCount" in (app / "TunnelManager+Connections.swift").read_text())


if __name__ == "__main__":
    unittest.main()
