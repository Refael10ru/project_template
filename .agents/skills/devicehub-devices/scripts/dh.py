# /// script
# requires-python = ">=3.9"
# dependencies = [
#   "devicehub-client @ git+https://github.com/VKCOM/devicehub.git@fd1eee5878b71bf72a66c7fef953fa1e85918e7c#subdirectory=test/api/devicehub_client",
#   "httpx>=0.20,<0.28",
# ]
# ///
"""DeviceHub device helper built on the official `devicehub_client`.

Run:  uv run scripts/dh.py <command> [...]      (from this skill's base directory)
Env:  DEVICEHUB_URL   server root, default http://127.0.0.1:7100 (no /api/v1)
      DEVICEHUB_TOKEN access token or JWT (Bearer)
      ADB             adb binary, default "adb"

Commands:
  token --mock-email E [--name N]    print a JWT from mock auth (dev servers only, valid 24h)
  token --create TITLE               print a long-lived access token (needs DEVICEHUB_TOKEN)
  list [--free] [--json] [-f k=v]    devices you can see (-f filters on any device field)
  mine [--json]                      devices you currently hold
  add-key [PUBKEY_FILE]              register an ADB public key (default ~/.android/adbkey.pub)
  lock (SERIAL | --any) [-f k=v] [--minutes N]   lock a device; prints its serial
  connect SERIAL                     remoteConnect + `adb connect`; prints host:port
  release (SERIAL | --all)           remote-disconnect + unlock (only devices you hold)
  reboot SERIAL                      reboot via DeviceHub adb, wait, verify boot_id changed

Exit code 0 = success; 1 = failure (message on stderr); 2 = nothing matched / nothing held
(list, mine, lock --any).
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
from pathlib import Path

import httpx
from devicehub_client import AuthenticatedClient
from devicehub_client.api.devices import get_device_by_serial, get_devices
from devicehub_client.api.user import (add_adb_public_key, add_user_device, create_access_token,
                                       delete_user_device_by_serial, get_user_devices,
                                       remote_connect_user_device_by_serial,
                                       remote_disconnect_user_device_by_serial)
from devicehub_client.models import AddAdbPublicKeyBody, AddUserDevicePayload, GetDevicesTarget

URL = os.environ.get("DEVICEHUB_URL", "http://127.0.0.1:7100").rstrip("/").removesuffix("/api/v1")
ADB = os.environ.get("ADB", "adb")
FIELDS = "serial,present,ready,using,owner,provider,platform,manufacturer,model,version,sdk,abi,remoteConnectUrl"


class Fail(Exception):
    pass


def log(msg):
    print(msg, file=sys.stderr, flush=True)


def client() -> AuthenticatedClient:
    tok = os.environ.get("DEVICEHUB_TOKEN")
    if not tok:
        raise Fail("DEVICEHUB_TOKEN is not set (see `token` command)")
    # base_url MUST include /api/v1: the generated client's paths start at /devices, /user/...
    return AuthenticatedClient(base_url=f"{URL}/api/v1", token=tok, timeout=httpx.Timeout(90))


def body(r) -> str:
    return r.content.decode(errors="replace")[:300]


def check(r, what, ok=(200,)):
    if r.status_code not in ok:
        raise Fail(f"{what}: HTTP {r.status_code} {body(r)}")
    return r


def adb(*args, serial=None, timeout=120):
    cmd = [ADB, *(["-s", serial] if serial else []), *args]
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except FileNotFoundError:
        raise Fail(f"`{ADB}` not found; install it (apt install adb / dnf install android-tools)")
    return (p.stdout + p.stderr).strip()


# ----------------------------------------------------------------- device data
def raw_devices(c, target=GetDevicesTarget.USER) -> list[dict]:
    r = check(get_devices.sync_detailed(client=c, target=target, fields=FIELDS), "list devices")
    return json.loads(r.content)["devices"]


def device(c, serial) -> dict | None:
    r = get_device_by_serial.sync_detailed(client=c, serial=serial)
    return json.loads(r.content)["device"] if r.status_code == 200 else None


def is_fake(d) -> bool:
    # `stf generate-fake-device` entries: provider FAKE/1, no device agent -> every lock times out (504)
    return str((d.get("provider") or {}).get("name", "")).upper().startswith("FAKE")


def is_free(d) -> bool:
    return bool(d and d.get("present") and d.get("ready") and not d.get("using") and not d.get("owner")
                and not is_fake(d))


def match(d, filters) -> bool:
    return all(str(d.get(k, "")).lower() == v.lower() or v.lower() in str(d.get(k, "")).lower()
               for k, v in filters.items())


def my_serials(c) -> list[str]:
    r = check(get_user_devices.sync_detailed(client=c), "list my devices")
    return [d["serial"] for d in json.loads(r.content)["devices"]]


# ----------------------------------------------------------------- operations
def register_key(c, path=None):
    p = Path(path) if path else Path(os.environ.get("ANDROID_USER_HOME", Path.home() / ".android")) / "adbkey.pub"
    if not p.exists():
        raise Fail(f"{p} not found; create one with `adb keygen {p.with_suffix('')}` or pass a .pub file to add-key")
    r = add_adb_public_key.sync_detailed(client=c, body=AddAdbPublicKeyBody(publickey=p.read_text().strip()))
    check(r, "register ADB key")
    return json.loads(r.content).get("fingerprint")


def ensure_key(c):
    try:
        register_key(c)  # lock answers 500 when the user has no ADB key at all
    except Fail as e:
        log(f"warning: {e}")


def lock(c, serial, minutes) -> None:
    # Use the BODY form (POST /user/devices). The path form POST /user/devices/{serial}
    # answers 403 "device not changed" on DeviceHub 1.5.2 because the server ignores the path serial.
    r = add_user_device.sync_detailed(
        client=c, body=AddUserDevicePayload(serial=serial, timeout=minutes * 60_000))
    if r.status_code == 200:
        return
    hint = {403: "already held by someone or not available",
            500: "server error - usually no ADB key registered for your user (run add-key)",
            504: "device agent did not answer - device offline, or a fake device (fake devices can never be locked)"}
    raise Fail(f"lock {serial}: HTTP {r.status_code} {body(r)} -> {hint.get(r.status_code, '')}")


def connect(c, serial) -> str:
    r = check(remote_connect_user_device_by_serial.sync_detailed(client=c, serial=serial),
              f"remoteConnect {serial} (you must hold the device)")
    addr = json.loads(r.content)["remoteConnectUrl"]
    deadline = time.monotonic() + 60
    state = ""
    while time.monotonic() < deadline:
        out = adb("connect", addr, timeout=30)
        state = adb("get-state", serial=addr, timeout=30)
        if "connected" in out and state == "device":
            return addr
        time.sleep(2)
    raise Fail(f"adb could not use {addr}: last state '{state}' "
               "('unauthorized' = your adbkey.pub is not registered; run add-key, then connect again)")


def release(c, serial) -> None:
    d = device(c, serial) or {}
    if d.get("remoteConnectUrl"):
        adb("disconnect", d["remoteConnectUrl"], timeout=30)
    remote_disconnect_user_device_by_serial.sync_detailed(client=c, serial=serial)  # 403 if not connected: fine
    check(delete_user_device_by_serial.sync_detailed(client=c, serial=serial), f"release {serial}")


def boot_id(addr) -> str:
    return adb("shell", "cat /proc/sys/kernel/random/boot_id", serial=addr)


def wait(what, fn, timeout, every=3):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            if fn():
                return
        except Exception:  # noqa: BLE001
            pass
        time.sleep(every)
    raise Fail(f"timed out after {timeout}s waiting for {what}")


def reboot(c, serial, minutes) -> None:
    if serial not in my_serials(c):
        ensure_key(c)
        lock(c, serial, minutes)
        log(f"locked {serial}")
    addr = connect(c, serial)
    before = boot_id(addr)
    log(f"boot_id before: {before}; rebooting via {addr}")
    adb("reboot", serial=addr, timeout=30)
    adb("disconnect", addr, timeout=30)
    wait("device to go offline in DeviceHub", lambda: not (device(c, serial) or {}).get("present"), 120, 2)
    log("device went offline")
    wait("device back present+ready in DeviceHub",
         lambda: (d := device(c, serial)) and d.get("present") and d.get("ready"), 420)
    if serial not in my_serials(c):  # the reboot restarts the device agent and can drop the lock
        log("lock was dropped by the reboot; locking again")
        lock(c, serial, minutes)
    addr = connect(c, serial)
    after = boot_id(addr)
    if not after or after == before:
        raise Fail(f"boot_id unchanged ({after}) - device did not restart")
    log(f"boot_id after: {after}")
    print(json.dumps({"serial": serial, "adb": addr, "boot_id_before": before, "boot_id_after": after}))


# ----------------------------------------------------------------- CLI
def parse_filters(items):
    out = {}
    for it in items or []:
        k, _, v = it.partition("=")
        out[k] = v
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    t = sub.add_parser("token")
    t.add_argument("--mock-email")
    t.add_argument("--name", default="agent")
    t.add_argument("--create", metavar="TITLE")
    ls = sub.add_parser("list")
    ls.add_argument("--free", action="store_true")
    ls.add_argument("--json", action="store_true")
    ls.add_argument("--all", action="store_true", help="target=origin (admin: every device)")
    ls.add_argument("-f", "--filter", action="append")
    mi = sub.add_parser("mine")
    mi.add_argument("--json", action="store_true")
    ak = sub.add_parser("add-key")
    ak.add_argument("pubkey", nargs="?")
    lk = sub.add_parser("lock")
    lk.add_argument("serial", nargs="?")
    lk.add_argument("--any", action="store_true")
    lk.add_argument("-f", "--filter", action="append")
    lk.add_argument("--minutes", type=int, default=30, help="idle auto-release (default 30)")
    cn = sub.add_parser("connect")
    cn.add_argument("serial")
    rl = sub.add_parser("release")
    rl.add_argument("serial", nargs="?")
    rl.add_argument("--all", action="store_true")
    rb = sub.add_parser("reboot")
    rb.add_argument("serial")
    rb.add_argument("--minutes", type=int, default=30)
    a = ap.parse_args(argv)

    try:
        if a.cmd == "token":
            if a.mock_email:
                r = httpx.post(f"{URL}/auth/api/v1/mock", json={"name": a.name, "email": a.mock_email}, timeout=30)
                if r.status_code != 200:
                    raise Fail(f"mock login: HTTP {r.status_code} {r.text[:200]} (server not in mock-auth mode?)")
                print(r.json()["jwt"])
            elif a.create:
                r = check(create_access_token.sync_detailed(client=client(), title=a.create), "create token", (200, 201))
                print(json.loads(r.content)["token"]["jwt"])
            else:
                raise Fail("token needs --mock-email or --create")
            return 0

        c = client()
        if a.cmd in ("list", "mine"):
            devs = raw_devices(c, GetDevicesTarget.ORIGIN if getattr(a, "all", False) else GetDevicesTarget.USER) \
                if a.cmd == "list" else json.loads(get_user_devices.sync_detailed(client=c).content)["devices"]
            if a.cmd == "list":
                f = parse_filters(a.filter)
                devs = [d for d in devs if match(d, f) and (not a.free or is_free(d))]
            if a.json:
                print(json.dumps(devs, indent=1))
            else:
                for d in devs:
                    owner = (d.get("owner") or {}).get("email", "-")
                    print(f"{d['serial']}\t{d.get('manufacturer', '')} {d.get('model', '')}\tAndroid {d.get('version', '?')}"
                          f" (sdk {d.get('sdk', '?')})\t{'FAKE' if is_fake(d) else 'free' if is_free(d) else 'in use' if d.get('using') or d.get('owner') else 'offline/not ready'}\towner={owner}")
            return 0 if devs else 2
        if a.cmd == "add-key":
            print(register_key(c, a.pubkey))
        elif a.cmd == "lock":
            ensure_key(c)
            if a.serial:
                lock(c, a.serial, a.minutes)
                print(a.serial)
            else:
                cands = [d for d in raw_devices(c) if is_free(d) and match(d, parse_filters(a.filter))]
                if not cands:
                    log("no free real device matches (fake devices are skipped: they cannot be locked)")
                    return 2
                errors = []
                for d in cands:  # 403 = someone took it between list and lock: try the next one
                    try:
                        lock(c, d["serial"], a.minutes)
                        print(d["serial"])
                        return 0
                    except Fail as e:
                        errors.append(str(e))
                raise Fail("could not lock any candidate:\n  " + "\n  ".join(errors))
        elif a.cmd == "connect":
            print(connect(c, a.serial))
        elif a.cmd == "release":
            serials = my_serials(c) if a.all else [a.serial] if a.serial else []
            if not serials:
                log("nothing to release" if a.all else "give SERIAL or --all")
                return 0 if a.all else 1
            for s in serials:
                release(c, s)
                print(f"released {s}")
        elif a.cmd == "reboot":
            reboot(c, a.serial, a.minutes)
        return 0
    except Fail as e:
        log(f"error: {e}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
