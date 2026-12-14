#!/usr/bin/env python3
"""The Proton VPN helper sees connections NetworkManager sees.

`protonvpn_ctl.py status` runs the Proton state machine in a fresh process,
which is blind to a connection another client (the GTK app, the CLI, an
earlier helper run) established: it reports Disconnected while an active
`ProtonVPN*` profile carries traffic. The helper therefore cross-checks
`nmcli con show --active` and upgrades a blind Disconnected to Connected.
These pin the parsing that check stands on, including the report that
motivated it: `ProtonVPN US-FREE#40:wireguard` active while status lied.
"""
import importlib.util
import unittest
from pathlib import Path

CTL = Path(__file__).resolve().parents[1] / "scripts/accounts/protonvpn_ctl.py"


def load():
    spec = importlib.util.spec_from_file_location("protonvpn_ctl", str(CTL))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class ActiveProtonProfiles(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.ctl = load()

    def test_finds_wireguard_style_while_ignoring_foreign_vpn(self):
        text = "ProtonVPN US-FREE#40:wireguard\nagmi_mumbai_dneg:vpn\n"
        self.assertEqual(self.ctl.active_proton_profiles(text), ["ProtonVPN US-FREE#40"])

    def test_finds_spaced_openvpn_style(self):
        self.assertEqual(self.ctl.active_proton_profiles("Proton VPN DE#12:vpn\n"), ["Proton VPN DE#12"])

    def test_prefix_match_is_case_insensitive(self):
        self.assertEqual(self.ctl.active_proton_profiles("protonvpn ch-free#99:wireguard\n"), ["protonvpn ch-free#99"])

    def test_ignores_non_proton_and_empty_input(self):
        self.assertEqual(self.ctl.active_proton_profiles("agmi_mumbai_dneg:vpn\n"), [])
        self.assertEqual(self.ctl.active_proton_profiles(""), [])
        self.assertEqual(self.ctl.active_proton_profiles(None), [])

    def test_ignores_non_tunnels_with_proton_names(self):
        text = "ProtonVPN Guest:802-11-wireless\nProton VPN LAN:802-3-ethernet\nProtonVPN:dummy\n"
        self.assertEqual(self.ctl.active_proton_profiles(text), [])

    def test_unescapes_nmcli_colons(self):
        self.assertEqual(self.ctl.active_proton_profiles("ProtonVPN EU\\:1:wireguard\n"), ["ProtonVPN EU:1"])


class SplitProfileName(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.ctl = load()

    def test_splits_server_and_country(self):
        self.assertEqual(self.ctl.split_profile_name("ProtonVPN US-FREE#40"), ("US-FREE#40", "US"))
        self.assertEqual(self.ctl.split_profile_name("Proton VPN DE#12"), ("DE#12", "DE"))

    def test_country_empty_when_not_alpha(self):
        self.assertEqual(self.ctl.split_profile_name("ProtonVPN 11#40"), ("11#40", ""))


if __name__ == "__main__":
    unittest.main()
