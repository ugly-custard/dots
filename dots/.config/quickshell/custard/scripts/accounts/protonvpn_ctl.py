#!/usr/bin/env python3
"""Proton VPN via the official app's keyring session (python-proton-vpn-api-core).

Prints exactly one JSON object. Commands: status | connect | disconnect.
The shell never sees the password: auth is the session the GTK app stored.
"""
import asyncio
import json
import subprocess
import sys

PREFIXES = ("protonvpn", "proton vpn")
EMPTY = {"state": "", "server": "", "country": "", "account": ""}


def active_proton_profiles(nmcli_text):
    """Proton profile names from `nmcli -t -f NAME,TYPE con show --active`."""
    names = []
    for line in (nmcli_text or "").splitlines():
        # escaped colons in names (\:) are not the field separator
        name, _, kind = line.rpartition(":")
        if kind not in ("vpn", "wireguard"):
            continue
        name = name.replace("\\:", ":").strip()
        if name.lower().startswith(PREFIXES):
            names.append(name)
    return names


def read_active_proton_profiles():
    out = subprocess.run(["nmcli", "-t", "-f", "NAME,TYPE", "con", "show", "--active"],
                         capture_output=True, text=True, timeout=10, check=True)
    return active_proton_profiles(out.stdout)


def split_profile_name(name):
    """("ProtonVPN US-FREE#40") -> ("US-FREE#40", "US")."""
    server = name
    for prefix in PREFIXES:
        if name.lower().startswith(prefix):
            server = name[len(prefix):].strip()
            break
    country = server[:2].upper() if server[:2].isalpha() else ""
    return server, country


def deactivate_proton_profiles():
    """Bring down live Proton NM profiles; a fresh API process is blind to
    connections other clients made, so NM is the only way to tear those down."""
    live = read_active_proton_profiles()
    failure = None
    for name in live:
        try:
            subprocess.run(["nmcli", "con", "down", "id", name],
                           capture_output=True, timeout=30, check=True)
        except (OSError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as exc:
            failure = exc  # still try the other profiles
    if failure is not None:
        raise failure
    if live and read_active_proton_profiles():
        raise RuntimeError("A Proton VPN profile is still active")


try:
    from proton.vpn.core.api import ProtonVPNAPI
    from proton.vpn.core.session_holder import ClientTypeMetadata
except Exception:  # noqa: BLE001 - any import failure means "not installed"
    ProtonVPNAPI = None


def state_name(state):
    return type(state).__name__ if state is not None else ""


def details(connector):
    server = getattr(connector.current_connection, "server_name", "") or ""
    country = server.split("#")[0][:2].upper()
    return server, country if country.isalpha() else ""


async def wait_for(connector, wanted, timeout=45.0):
    loop = asyncio.get_running_loop()
    deadline = loop.time() + timeout
    while loop.time() < deadline:
        name = state_name(connector.current_state)
        if name in wanted or name == "Error":
            return name
        await asyncio.sleep(0.3)
    return state_name(connector.current_state)


def nm_fallback():
    """(state, server, country) upgraded by NM when the API process is blind."""
    live = read_active_proton_profiles()
    if not live:
        return "", "", ""
    server, country = split_profile_name(live[0])
    return "Connected", server, country


async def do_status(api, connector):
    if state_name(connector.current_state) == "Connected":
        server, country = details(connector)
        state = "Connected"
    else:
        state, server, country = nm_fallback()
        if not state:
            state = state_name(connector.current_state)
    return {"installed": True, "logged_in": True, "state": state,
            "server": server, "country": country, "account": api.account_name or ""}


async def do_connect(api, connector):
    deactivate_proton_profiles()  # never stack a new profile onto a live one
    await api.refresher.enable()
    try:
        server = api.server_list.get_fastest()
        await connector.connect(connector.get_vpn_server(server, api.refresher.client_config))
        name = await wait_for(connector, ("Connected",))
    finally:
        await api.refresher.disable()
    srv, ctry = details(connector)
    return {"ok": name == "Connected", "state": name,
            "server": srv or server.name, "country": ctry or server.exit_country}


async def do_disconnect(api, connector):
    try:
        await connector.disconnect()
        await wait_for(connector, ("Disconnected",))
    except Exception:  # noqa: BLE001 - blind connector; NM teardown below is the real one
        pass
    deactivate_proton_profiles()
    return {"ok": True, "state": "Disconnected"}


async def run(cmd):
    """Returns (json_dict, exit_code)."""
    api = ProtonVPNAPI(ClientTypeMetadata(type="cli")) if ProtonVPNAPI is not None else None
    if api is None or not api.is_user_logged_in():
        if cmd == "status":
            return {"installed": api is not None, "logged_in": False, **EMPTY}, 0
        error = "Proton VPN API unavailable" if api is None else "Not logged in to Proton VPN"
        return {"ok": False, "error": error}, 1
    connector = await api.get_vpn_connector()
    if cmd == "status":
        return await do_status(api, connector), 0
    result = await (do_connect if cmd == "connect" else do_disconnect)(api, connector)
    return result, 0 if result["ok"] else 1


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "status"
    if cmd not in ("status", "connect", "disconnect"):
        print(json.dumps({"error": "usage: status|connect|disconnect"}))
        return 2
    try:
        result, code = asyncio.run(run(cmd))
    except Exception as e:  # noqa: BLE001 - one JSON line, always
        print(json.dumps({"error": f"{type(e).__name__}: {e}"}))
        return 1
    print(json.dumps(result))
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv))
