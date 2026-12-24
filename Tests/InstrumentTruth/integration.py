import unittest
from pathlib import Path

source = Path("Sources/AetherRouteApp/AetherInstrumentGraphics.swift").read_text()


class InstrumentTruth(unittest.TestCase):
    def test_rule_distribution(self):
        self.assertFalse("progress: tunnel.isConnected ? 0.82" in source)
        self.assertTrue("RuleDistributionBar(" in source and ".proxyRuleCount" in source)
        rules = Path("Sources/AetherRouteApp/RulesPageView.swift").read_text()
        self.assertFalse("max(rawWidth - gap, 4)" in rules)

    def test_identity(self):
        self.assertTrue("app.groupingKey" in source)

    def test_latency(self):
        self.assertFalse("isFast: idx <" in source or "member.hashValue" in source)
        self.assertTrue("InstrumentMetrics.latency" in source)

    def test_availability(self):
        self.assertFalse("$0 < total / 2 ? .ready" in source or "idx % combined.count" in source)
        self.assertTrue("case .unavailable:" in source)

    def test_split(self):
        self.assertFalse("direct == 0 ? 100" in source or "Double(columns) * 0.75" in source)
        self.assertEqual(source.count("InstrumentMetrics.Split("), 2)

    def test_memory(self):
        self.assertFalse("117.0 *" in source or "ratio > 0.80" in source)

    def test_traffic(self):
        self.assertFalse("max(sum, 1024)" in source or "max(0.08, min(0.88" in source)
        self.assertTrue("InstrumentMetrics.Traffic" in source)


if __name__ == "__main__":
    unittest.main()
