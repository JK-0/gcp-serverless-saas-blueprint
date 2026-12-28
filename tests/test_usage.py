"""Tests for the usage report, against fake metrics."""
import sys
import unittest
from datetime import datetime, timezone
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).parent.parent / "scripts"))
import usage  # noqa: E402

NOW = datetime(2030, 1, 20, tzinfo=timezone.utc)


def run(values, projects=("one",), fail_at=80):
    """values: metric name ending -> value returned for each project."""
    def fetch(url, token):
        for ending, value in values.items():
            if usage.urllib.parse.quote_plus(ending) in url:
                return {"timeSeries": [{"points": [{"value": value}]}]}
        return {}
    with mock.patch.object(usage, "fetch", fetch), mock.patch("builtins.print"):
        return usage.report(projects, fail_at, NOW, "token")


class UsageTest(unittest.TestCase):
    def test_no_traffic_is_zero(self):
        self.assertFalse(run({}))

    def test_fails_at_the_limit_but_not_below(self):
        self.assertFalse(run({"cpu/allocation_time": {"doubleValue": 143_999}}))
        self.assertTrue(run({"cpu/allocation_time": {"doubleValue": 144_000}}))

    def test_any_allowance_can_fail(self):
        self.assertTrue(run({"memory/allocation_time": {"doubleValue": 300_000}}))

    def test_reads_whole_numbers_sent_as_text(self):
        self.assertTrue(run({"request_count": {"int64Value": "1600000"}}))

    def test_projects_are_added_together(self):
        half = {"cpu/allocation_time": {"doubleValue": 72_000}}
        self.assertFalse(run(half))
        self.assertTrue(run(half, projects=("one", "two")))

    def test_without_fail_at_it_only_reports(self):
        self.assertFalse(run({"cpu/allocation_time": {"doubleValue": 999_999}}, fail_at=None))

    def test_month_starts_at_midnight_pacific(self):
        early = datetime(2030, 2, 1, 5, tzinfo=timezone.utc)  # Still 31 January in California.
        self.assertEqual(usage.month_start(early), datetime(2030, 1, 1, 8, tzinfo=timezone.utc))
        summer = datetime(2030, 7, 15, tzinfo=timezone.utc)
        self.assertEqual(usage.month_start(summer), datetime(2030, 7, 1, 7, tzinfo=timezone.utc))


if __name__ == "__main__":
    unittest.main()
