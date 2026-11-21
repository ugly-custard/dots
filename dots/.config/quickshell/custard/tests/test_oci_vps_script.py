#!/usr/bin/env python3
"""scripts/oci/vps_status.py: profile discovery, scoping, and the meter maths.

Everything here runs offline. The HTTP surface is one stub whose `get`/`post`
raise `URLError`, which is exactly what the script already treats as "that
optional call did not answer" - so the pure decisions (which profiles exist,
what belongs to the tenancy versus the instance, how a month is projected) can
be driven without a tenancy.

The profile tests are the reason this file exists. `[DEFAULT]` is a real OCI
profile, and `configparser` treats that name as its magic fallback section:
`.sections()` omits it, so enumerating profiles naively skips the user's FIRST
account entirely, and its keys are inherited by every other section, so a second
account missing a `region` silently signs against the first account's. Both are
silent, and both are cross-account.
"""

import datetime
import importlib.util
import sys
import tempfile
import unittest
import urllib.error
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "oci" / "vps_status.py"

SPEC = importlib.util.spec_from_file_location("vps_status", SCRIPT)
vps_status = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(vps_status)


TWO_ACCOUNTS = """\
[DEFAULT]
user=ocid1.user.oc1..aaaa
fingerprint=aa:bb:cc
key_file=~/.oci/key_a.pem
tenancy=ocid1.tenancy.oc1..aaaa
region=eu-frankfurt-1

[SECOND]
user=ocid1.user.oc1..bbbb
fingerprint=dd:ee:ff
key_file=~/.oci/key_b.pem
tenancy=ocid1.tenancy.oc1..bbbb
region=ap-mumbai-1
"""


def write_config(text: str) -> str:
    handle = tempfile.NamedTemporaryFile("w", suffix=".oci", delete=False)
    handle.write(text)
    handle.close()
    return handle.name


class OfflineSigner:
    """A Signer whose every call declines, the way an unreachable API does."""

    def __init__(self, region="eu-frankfurt-1", tenancy="ocid1.tenancy.oc1..aaaa"):
        self.region = region
        self.tenancy = tenancy
        self.profile = "DEFAULT"

    def get(self, host, path):
        raise urllib.error.URLError("offline")

    def post(self, host, path, body):
        raise urllib.error.URLError("offline")


class Profiles(unittest.TestCase):
    def test_default_is_listed_like_any_other_profile(self):
        """The first account lives in [DEFAULT] on every machine `oci setup
        config` has touched, so a discovery that cannot see it finds one of the
        user's two accounts and reports the other as all there is."""
        path = write_config(TWO_ACCOUNTS)
        self.assertEqual(vps_status.profiles(path), ["DEFAULT", "SECOND"])

    def test_a_profile_does_not_inherit_another_accounts_keys(self):
        """configparser's fallback section would hand [SECOND] the first
        account's region and tenancy. Signing account B's request against
        account A's region is not an error anyone sees - it is a 404, or worse,
        the wrong tenancy's data under the right name."""
        path = write_config(
            "[DEFAULT]\n"
            "user=u\nfingerprint=f\nkey_file=k\n"
            "tenancy=ocid1.tenancy.oc1..aaaa\nregion=eu-frankfurt-1\n"
            "\n[SECOND]\ntenancy=ocid1.tenancy.oc1..bbbb\n"
        )
        parser = vps_status._read_config(path)
        self.assertEqual(parser["SECOND"].get("region"), None)
        self.assertEqual(parser["SECOND"].get("user"), None)
        self.assertEqual(parser["DEFAULT"]["region"], "eu-frankfurt-1")

    def test_a_missing_config_is_explained_not_crashed(self):
        with self.assertRaises(RuntimeError) as caught:
            vps_status.profiles("/nonexistent/.oci/config")
        self.assertIn("oci setup config", str(caught.exception))


class UsageFolding(unittest.TestCase):
    ITEMS = [
        {"skuPartNumber": vps_status.SKU_OCPU, "skuName": "OCPU", "computedQuantity": "10",
         "timeUsageStarted": "2026-09-01T00:00:00Z", "resourceId": "ocid1.instance.a"},
        {"skuPartNumber": vps_status.SKU_OCPU, "skuName": "OCPU", "computedQuantity": "5",
         "timeUsageStarted": "2026-09-02T00:00:00Z", "resourceId": "ocid1.instance.a"},
        {"skuPartNumber": vps_status.SKU_OCPU, "skuName": "OCPU", "computedQuantity": "3",
         "timeUsageStarted": "2026-09-02T00:00:00Z", "resourceId": "ocid1.instance.b"},
        # Egress is metered at the tenancy, with no resource behind it.
        {"skuPartNumber": vps_status.SKU_EGRESS, "skuName": "Egress", "computedQuantity": "2.5",
         "timeUsageStarted": "2026-09-02T00:00:00Z"},
    ]

    def test_totals_are_the_tenancys(self):
        folded = vps_status.summarise_usage(self.ITEMS)
        self.assertEqual(folded["totals"][vps_status.SKU_OCPU]["quantity"], 18.0)
        self.assertEqual(folded["totals"][vps_status.SKU_EGRESS]["quantity"], 2.5)

    def test_days_are_summed_across_the_resources_that_share_them(self):
        folded = vps_status.summarise_usage(self.ITEMS)
        daily = folded["daily"][vps_status.SKU_OCPU]
        self.assertEqual(daily["2026-09-01"], 10.0)
        self.assertEqual(daily["2026-09-02"], 8.0)

    def test_each_instance_draw_is_attributed_separately(self):
        """Which box is eating the account's allowance is the question two
        instances on one grant actually raises."""
        folded = vps_status.summarise_usage(self.ITEMS)
        self.assertEqual(folded["byResource"]["ocid1.instance.a"][vps_status.SKU_OCPU], 15.0)
        self.assertEqual(folded["byResource"]["ocid1.instance.b"][vps_status.SKU_OCPU], 3.0)

    def test_an_unattributed_sku_is_absent_rather_than_zero(self):
        folded = vps_status.summarise_usage(self.ITEMS)
        for drawn in folded["byResource"].values():
            self.assertNotIn(vps_status.SKU_EGRESS, drawn)


class TenancyScoping(unittest.TestCase):
    NOW = datetime.datetime(2026, 9, 16, 12, 0, tzinfo=datetime.timezone.utc)

    def instances(self, *shapes):
        return [
            {"id": f"ocid{index}", "state": state, "ocpus": ocpus, "memoryGb": memory,
             "storage": {"bootSizeGb": boot}}
            for index, (state, ocpus, memory, boot) in enumerate(shapes)
        ]

    def test_projection_adds_up_every_running_instance(self):
        """Two boxes draw on one grant at once. Projecting from a single
        instance's shape - which is what a single-instance panel did - reports
        half the burn rate of an account running two."""
        usage = {"totals": {}, "daily": {}, "byResource": {}}
        one = vps_status.tenancy_block(
            OfflineSigner(), self.NOW, self.instances(("RUNNING", 2.0, 12.0, 50.0)), usage, [])
        two = vps_status.tenancy_block(
            OfflineSigner(), self.NOW,
            self.instances(("RUNNING", 2.0, 12.0, 50.0), ("RUNNING", 2.0, 12.0, 50.0)), usage, [])
        self.assertGreater(two["freeTier"]["ocpu"]["projected"],
                           one["freeTier"]["ocpu"]["projected"] * 1.9)

    def test_a_stopped_instance_adds_nothing_to_the_projection(self):
        usage = {"totals": {}, "daily": {}, "byResource": {}}
        running_only = vps_status.tenancy_block(
            OfflineSigner(), self.NOW, self.instances(("RUNNING", 2.0, 12.0, 50.0)), usage, [])
        with_stopped = vps_status.tenancy_block(
            OfflineSigner(), self.NOW,
            self.instances(("RUNNING", 2.0, 12.0, 50.0), ("STOPPED", 4.0, 24.0, 50.0)), usage, [])
        self.assertEqual(with_stopped["freeTier"]["ocpu"]["projected"],
                         running_only["freeTier"]["ocpu"]["projected"])

    def test_storage_counts_every_instances_boot_volume(self):
        """The 200 GB is the account's, so both boxes' boot volumes spend it."""
        usage = {"totals": {}, "daily": {}, "byResource": {}}
        block = vps_status.tenancy_block(
            OfflineSigner(), self.NOW,
            self.instances(("RUNNING", 1.0, 6.0, 47.0), ("STOPPED", 1.0, 6.0, 100.0)), usage, [])
        self.assertEqual(block["storage"]["bootGb"], 147.0)
        self.assertEqual(block["storage"]["allocatedGb"], 147.0)
        self.assertFalse(block["storage"]["allocationFull"])


class Meters(unittest.TestCase):
    def test_bands_escalate_on_the_documented_thresholds(self):
        self.assertEqual(vps_status.guard_status(10), "safe")
        self.assertEqual(vps_status.guard_status(75), "watch")
        self.assertEqual(vps_status.guard_status(90), "critical")
        self.assertEqual(vps_status.guard_status(101), "over")

    def test_a_meter_reports_both_now_and_month_end(self):
        block = vps_status.meter(1500.0, vps_status.OCPU_HOUR_LIMIT, 2900.0)
        self.assertEqual(block["percent"], 50.0)
        self.assertEqual(block["status"], "safe")
        self.assertEqual(block["projectedStatus"], "critical")

    def test_a_limitless_meter_does_not_divide_by_zero(self):
        self.assertEqual(vps_status.meter(5.0, 0.0, 9.0)["percent"], 0.0)


class InstanceScoping(unittest.TestCase):
    RAW = {
        "id": "ocid1.instance.a", "displayName": "arm-box", "lifecycleState": "RUNNING",
        "shape": "VM.Standard.A1.Flex", "availabilityDomain": "AD-1", "_compartmentId": "c1",
        "shapeConfig": {"ocpus": 4, "memoryInGBs": 24, "processorDescription": "Ampere"},
    }

    def test_an_instance_carries_its_own_attributed_draw(self):
        block = vps_status.instance_block(
            OfflineSigner(), self.RAW,
            {"ocid1.instance.a": {vps_status.SKU_OCPU: 1180.0}})
        self.assertTrue(block["usage"]["attributed"])
        self.assertEqual(block["usage"]["ocpuHours"], 1180.0)

    def test_an_unattributed_instance_says_so_rather_than_claiming_zero(self):
        block = vps_status.instance_block(OfflineSigner(), self.RAW, {})
        self.assertFalse(block["usage"]["attributed"])

    def test_a_stopped_instance_is_not_asked_for_live_metrics(self):
        """A stopped box has no agent reporting, so the seven Monitoring
        queries can only answer 'nothing' - at the cost of seven round trips."""
        asked = []

        class CountingSigner(OfflineSigner):
            def post(self, host, path, body):
                asked.append(path)
                raise urllib.error.URLError("offline")

        stopped = dict(self.RAW, lifecycleState="STOPPED")
        block = vps_status.instance_block(CountingSigner(), stopped, {})
        self.assertEqual(block["live"], {})
        self.assertEqual(asked, [])

    def test_a_running_instance_is(self):
        asked = []

        class CountingSigner(OfflineSigner):
            def post(self, host, path, body):
                asked.append(path)
                raise urllib.error.URLError("offline")

        vps_status.instance_block(CountingSigner(), self.RAW, {})
        self.assertTrue(asked)


class AccountIsolation(unittest.TestCase):
    def test_one_broken_account_does_not_take_the_others_down(self):
        """An expired key in the second profile must cost that card its
        contents and nothing else - the same rule the matugen appliers learned
        when one broken config starved every theme after it."""
        original_account_block = vps_status.account_block
        original_profiles = vps_status.profiles
        vps_status.profiles = lambda *args: ["DEFAULT", "SECOND"]
        try:
            def fake(profile):
                if profile == "SECOND":
                    raise RuntimeError("key is expired")
                return {"profile": profile, "ok": True, "instances": [{"name": "arm-box"}]}

            vps_status.account_block = fake
            document = vps_status.build_all([])
        finally:
            vps_status.account_block = original_account_block
            vps_status.profiles = original_profiles

        self.assertTrue(document["ok"])
        first, second = document["accounts"]
        self.assertTrue(first["ok"])
        self.assertEqual(first["instances"][0]["name"], "arm-box")
        self.assertFalse(second["ok"])
        self.assertIn("expired", second["error"])
        self.assertEqual(second["instances"], [])


if __name__ == "__main__":
    sys.exit(0 if unittest.main(exit=False).result.wasSuccessful() else 1)
