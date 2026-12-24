import unittest
from pathlib import Path

app = Path("Sources/AetherRouteApp")


class Performance(unittest.TestCase):
    def test_no_unfiltered_rule_index(self):
        body = (app / "RulesPageView.swift").read_text().split("private func rebuildDisplayedProfileRules()")[1]
        self.assertLess(body.index("trimmed.isEmpty"), body.index(".map(IndexedProfileRule.init"))

    def test_live_snapshot_key(self):
        body = (app / "ConnectionsPageView.swift").read_text().split("private struct InputsKey: Equatable")[1].split("    @Published")[0]
        self.assertFalse("let snapshot: NetworkTelemetrySnapshot?" in body)
        self.assertTrue("telemetry.snapshotRevision" in body)

    def test_background_log_filter(self):
        body = (app / "LiveLogStore.swift").read_text()
        self.assertTrue("filterTask?.cancel()" in body)
        self.assertTrue("Task.detached" in body.split("private func recomputeFilteredEntries()")[1].split("func activate")[0])


if __name__ == "__main__":
    unittest.main()
