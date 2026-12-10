---
name: devicehub-devices
description: Use when a task involves DeviceHub (VKCOM/devicehub, the OpenSTF/DeviceFarmer fork) or an STF-style Android device farm - finding free devices, locking/reserving or releasing them, getting an `adb connect` address or adb shell on a farm device, rebooting a farm device, calling the DeviceHub REST API or its Python client devicehub_client, or when DeviceHub answers 403/500/504 on lock, adb says "unauthorized", or a device never appears in the farm.
---

# DeviceHub devices

DeviceHub exposes a REST API at `<server>/api/v1` (Bearer token) for listing, locking ("using"),
remote-adb-connecting and releasing Android devices. The official Python client is
`devicehub_client` (generated from the API spec, not on PyPI). This skill bundles a CLI built on it.

All paths below are relative to this skill's base directory. Run commands in a shell from there.
Needs `uv` (installs the script's pinned dependencies on first run) and `adb`:
`sudo apt install adb` / `sudo dnf install android-tools`; `uv` via `pipx install uv` or
`curl -LsSf https://astral.sh/uv/install.sh | sh`.

## Workflow

1. **Configure** (once per shell):
   ```bash
   export DEVICEHUB_URL=https://devicehub.example.com     # server root, no /api/v1
   export DEVICEHUB_TOKEN=<token>                          # UI: Settings -> Keys
   ```
   On a mock-auth dev server (e.g. the bundled local one) get a token with
   `uv run -q scripts/dh.py token --mock-email you@example.com` (JWT, valid 24 h); for long jobs mint a
   long-lived one with `uv run -q scripts/dh.py token --create <title>`.
2. **Find** devices: `uv run -q scripts/dh.py list --free [-f model=Pixel] [-f sdk=34] [--json]`.
   `-f` matches any device field (case-insensitive substring). `--free` = present, ready, unowned
   and **not fake**. Exit code 2 = nothing matched: stop and tell the user there is no lockable
   device - if `list` (without `--free`) shows only `FAKE` rows, the farm has no real phones.
3. **Lock**: `uv run -q scripts/dh.py lock --any -f model=Pixel --minutes 30` (or `lock <serial>`).
   Prints the serial. Registers `~/.android/adbkey.pub` first (create one without starting a server
   with `adb keygen ~/.android/adbkey`; register another key file with `dh.py add-key <file.pub>`),
   tries the next candidate on 403, skips fake devices. The lock auto-expires after `--minutes` of idleness.
4. **Connect adb**: `ADDR=$(uv run -q scripts/dh.py connect <serial>)` → `host:port`; then
   `adb -s "$ADDR" shell ...`, `adb -s "$ADDR" install app.apk`, etc. Needs `adb` installed
   (`sudo apt install adb` or `sudo dnf install android-tools`).
5. **Reboot** (optional): `uv run -q scripts/dh.py reboot <serial>` reboots through DeviceHub's adb
   connection, waits for the device to return, re-locks if the reboot dropped the lock, reconnects
   and prints JSON with `boot_id_before`/`boot_id_after` (different = proven restart).
   There is no reboot REST endpoint; adb is the only way.
6. **Release** - always, also on failure: `uv run -q scripts/dh.py release <serial>` or
   `uv run -q scripts/dh.py release --all` (prints "nothing to release" and exits 0 if you hold
   none). Only your own devices can be released (403 otherwise). `dh.py mine` lists what you
   hold (exit 2 = nothing).

The first `uv run` downloads `devicehub_client` from the DeviceHub git repo (pinned commit) and
`httpx`; afterwards it is cached.

## Runnable example

```bash
export DEVICEHUB_URL=http://127.0.0.1:7100
export DEVICEHUB_TOKEN=$(uv run -q scripts/dh.py token --mock-email agent@example.com)
SERIAL=$(uv run -q scripts/dh.py lock --any --minutes 20) || exit 1
trap 'uv run -q scripts/dh.py release "$SERIAL"' EXIT
ADDR=$(uv run -q scripts/dh.py connect "$SERIAL")
adb -s "$ADDR" shell getprop ro.product.model
```

## Using the client directly (Python)

```python
from devicehub_client import AuthenticatedClient
from devicehub_client.api.devices import get_devices
from devicehub_client.api.user import add_user_device, remote_connect_user_device_by_serial, delete_user_device_by_serial
from devicehub_client.models import AddUserDevicePayload, GetDevicesTarget

c = AuthenticatedClient(base_url=f"{url}/api/v1", token=token)          # /api/v1 is REQUIRED
devs = get_devices.sync(client=c, target=GetDevicesTarget.USER, fields="serial,present,ready,using,owner").devices
r = add_user_device.sync_detailed(client=c, body=AddUserDevicePayload(serial=s, timeout=30 * 60_000))
url = remote_connect_user_device_by_serial.sync(client=c, serial=s).remote_connect_url
delete_user_device_by_serial.sync_detailed(client=c, serial=s)
```
Use `sync_detailed` when you need the status code (`sync` returns `None` on non-200). Install in a
uv project with:
`uv add "devicehub-client @ git+https://github.com/VKCOM/devicehub.git@fd1eee5878b71bf72a66c7fef953fa1e85918e7c#subdirectory=test/api/devicehub_client"`.
`scripts/dh.py` is a working reference for every call.

## Quick reference

| Operation | Client call (`devicehub_client.api.…`) | HTTP | Expected codes |
|---|---|---|---|
| List devices | `devices.get_devices(target=, fields=)` | `GET /devices` | 200 |
| One device | `devices.get_device_by_serial(serial=)` | `GET /devices/{serial}` | 200, 404 |
| My devices | `user.get_user_devices()` | `GET /user/devices` | 200 |
| Register ADB key | `user.add_adb_public_key(body=AddAdbPublicKeyBody(publickey=))` | `POST /user/adbPublicKeys` | 200 (also if already known) |
| Lock | `user.add_user_device(body=AddUserDevicePayload(serial=, timeout=ms))` | `POST /user/devices` | 200; 403 taken; 500 no ADB key; 504 device agent silent |
| Remote adb on | `user.remote_connect_user_device_by_serial(serial=)` | `POST /user/devices/{serial}/remoteConnect` | 200 `remoteConnectUrl`; 403 not yours |
| Remote adb off | `user.remote_disconnect_user_device_by_serial(serial=)` | `DELETE …/remoteConnect` | 200; 403 |
| Release | `user.delete_user_device_by_serial(serial=)` | `DELETE /user/devices/{serial}` | 200; 403 not yours |
| Lock + adb in one call | `autotests.use_and_connect_device(body=UseAndConnectDeviceBody(serial=))` | `POST /autotests/useDevice` | 200 `remoteConnectUrl`; 504 |
| Long-lived token | `user.create_access_token(title=)` | `POST /user/accessTokens` | 201 |
| Login (mock auth only) | – plain HTTP | `POST /auth/api/v1/mock` `{name,email}` | 200 `jwt` |

**Every endpoint** (95 operations + auth), with client function, parameters, codes and which ones
were exercised against a live server: see `reference/endpoints.md` in this skill's base directory.
Regenerate it for another server with
`uv run scripts/gen_endpoints.py --spec "$DEVICEHUB_URL/api/v1/scheme" --token "$DEVICEHUB_TOKEN"`.

## Pitfalls

- **Lock returns 500 "Internal Server Error"**: your user has no ADB public key. Register one
  (`dh.py add-key`) before locking. `dh.py lock` does this automatically.
- **Order of lock errors**: the ADB-key check fails first (500, instantly), then the device agent
  (504 after ~20 s). A 500 on a fake device therefore still means "no key".
- **Lock returns 504 "Device is not responding" after ~20 s**: the device's agent did not answer
  (device offline/booting, provider down) - or it is a *fake* device. Fake devices
  (`stf generate-fake-device`, provider name `FAKE/1`) are database rows only: they list fine but can
  **never** be locked. Do not retry them.
- **Path-form lock is broken**: `POST /user/devices/{serial}` (`add_user_device_v2`) returns
  403 "device not changed" even for a free device. Use the body form `POST /user/devices`.
- **Locking is real and exclusive**: a 403 on lock means someone else holds it - pick another.
  Remote connect and release also 403 unless you hold the device.
- **Locks expire**: after `timeout` ms idle (default: the group's timeout). Long jobs: pass a larger
  `--minutes`. A **reboot can drop the lock** (the device agent restarts) - check `user.get_user_devices`
  afterwards and re-lock; `dh.py reboot` does this.
- **`adb` says "unauthorized" / connect fails**: the key adb is using (`~/.android/adbkey.pub`) is not
  registered for your DeviceHub user. Register it, then reconnect.
- **`base_url` must end in `/api/v1`** for `AuthenticatedClient`; the repo's own README example omits it.
- **Spec version**: the client was generated from spec 1.4.7; the 1.5.2 server image serves the same
  1.4.7 spec (all 95 operations identical, only tag order differs). If your server is newer, diff
  `GET /api/v1/scheme` against the client and regenerate if needed. `/api/v1/swagger.json` is 404 -
  the live spec is at `/api/v1/scheme`.
- **Mock JWTs expire after 24 h.** Use an access token for anything long-running.
- **`GET /devices/fake` creates a fake device** each call despite being a GET.

## Local test server (Docker, Linux)

`bash scripts/server.sh up` starts MongoDB + DeviceHub (`stf local`, mock auth) from
`scripts/compose.yaml`, with UI/API on `http://127.0.0.1:7100` and device ports 7400-7500 on
localhost. DeviceHub uses the **host's** adb server, so USB phones plugged into this machine appear
(first time ~1 min while it installs its agent). `bash scripts/server.sh fake 3` adds fake devices
(listing only), `bash scripts/server.sh down` removes everything.

- `up` restarts adb with **`adb -a`**, which makes the adb server listen on **all interfaces**: anyone
  on the LAN can reach port 5037 until `down`. Don't run it on untrusted networks.
- **Phone never appears**: `docker compose -f scripts/compose.yaml logs devicehub | grep -a ADBObserver`.
  `ECONNREFUSED host.docker.internal:5037` means the adb server isn't listening on all interfaces, or
  a firewall (ufw/firewalld) blocks Docker → host port 5037; allow it from the docker bridge.
