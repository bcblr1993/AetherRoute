import unittest
from verify_ui_memory_soak import report


class UIMemorySoakTests(unittest.TestCase):
    def test_short_run_does_not_prove_a_day(self):
        with self.assertRaises(ValueError):
            report([(i, 90) for i in range(0, 28810, 2)])

    def test_missing_period_is_not_a_pass(self):
        with self.assertRaises(ValueError):
            report([(i, 90) for i in range(0, 86404, 2) if not 3600 < i < 7200])

    def test_growth_and_peak_are_visible_at_each_checkpoint(self):
        results = report([(i, 88 if i < 50000 else 90) for i in range(0, 86404, 2)])
        self.assertEqual([entry['hours'] for entry in results], [8, 24])
        self.assertEqual([entry['peakMiB'] for entry in results], [88, 90])
        self.assertEqual([entry['growthMiB'] for entry in results], [0, 2])

    def test_rejects_nonfinite_values_or_restarted_clock(self):
        for invalid in [(10, float('nan')), (-1, 91), (1, -90)]:
            with self.assertRaises(ValueError):
                report([(0, 90), invalid] + [(i, 90) for i in range(12, 86404, 2)])


if __name__ == '__main__':
    unittest.main()
