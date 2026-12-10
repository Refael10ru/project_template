# /// script
# requires-python = ">=3.9"
# dependencies = ["pyyaml>=6", "httpx>=0.20"]
# ///
"""Generate a Markdown reference of every DeviceHub REST endpoint from its OpenAPI spec.

Usage:
  uv run scripts/gen_endpoints.py --spec https://HOST/api/v1/scheme --token TOKEN > endpoints.md
  uv run scripts/gen_endpoints.py --spec path/to/api_v1.yaml [--observed observed.json] > endpoints.md

--observed: optional JSON {"METHOD /path": [status, ...]} recorded from real calls; those rows are
marked "called" with the codes seen, all others "spec only".
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

import httpx
import yaml

METHODS = ("get", "post", "put", "patch", "delete")


def snake(name: str) -> str:
    # openapi-python-client naming: camelCase -> snake_case
    s = re.sub(r"(?<=[a-z0-9])([A-Z])", r"_\1", name)
    s = re.sub(r"([A-Z]+)([A-Z][a-z])", r"\1_\2", s)
    return re.sub(r"[^a-zA-Z0-9]+", "_", s).strip("_").lower()


def load_spec(src: str, token: str | None) -> dict:
    if src.startswith(("http://", "https://")):
        h = {"Authorization": f"Bearer {token}"} if token else {}
        r = httpx.get(src, headers=h, timeout=30, follow_redirects=False)
        r.raise_for_status()
        return r.json()
    return yaml.safe_load(Path(src).read_text())


def resolve(spec: dict, obj: dict) -> dict:
    while isinstance(obj, dict) and "$ref" in obj:
        node = spec
        for part in obj["$ref"].lstrip("#/").split("/"):
            node = node[part]
        obj = node
    return obj or {}


def body_fields(spec: dict, op: dict) -> str:
    rb = op.get("requestBody")
    if not rb:
        return ""
    content = rb.get("content") or {}
    schema = resolve(spec, (content.get("application/json") or next(iter(content.values()), {})).get("schema", {}))
    props = schema.get("properties") or {}
    if schema.get("type") == "array":
        return "JSON array"
    req = set(schema.get("required") or [])
    if not props:
        return "body" + (" (required)" if rb.get("required") else "")
    return ", ".join(f"`{k}`" + ("*" if k in req else "") for k in props)


def params(op: dict, path_item: dict) -> str:
    out = []
    for p in (path_item.get("parameters") or []) + (op.get("parameters") or []):
        out.append(f"`{p['name']}`" + ("*" if p.get("required") else "") + ("" if p.get("in") == "path" else f" ({p['in']})"))
    return ", ".join(out)


def codes(op: dict) -> tuple[str, str]:
    ok, err = [], []
    for code, resp in (op.get("responses") or {}).items():
        if code == "default":
            err += re.findall(r"\*\s*(\d{3})", resp.get("description", ""))
        elif str(code).startswith(("2", "3")):
            ok.append(str(code))
        else:
            err.append(str(code))
    return ", ".join(ok), ", ".join(dict.fromkeys(err))


def clean(text: str) -> str:
    return " ".join((text or "").split()).replace("|", "\\|")


EXTRAS = """
## Outside the `/api/v1` spec

Not in the OpenAPI document and not in `devicehub_client`; call them with plain HTTP (e.g. `httpx`).
Checked against DeviceHub 1.5.2 running `stf local` (mock auth).

| Method | Path | What it does | Auth | Body | OK | Errors | Checked |
|---|---|---|---|---|---|---|---|
| `POST` | `/auth/api/v1/mock` | Mock-auth login (servers started with mock auth, e.g. `stf local`); returns `{"jwt": ...}` valid 24 h. Creates the user on first login. | none | `name`*, `email`* (valid address) | 200 | 400 (validation) | called: 200 |
| `GET` | `/auth/contact` | Support URL; handy liveness check for the auth unit | none | – | 200 | – | called: 200 |
| `GET` | `/auth/docs` | Docs URL | none | – | 200 | – | spec only (from source) |
| `GET` | `/api/v1/scheme` | The live OpenAPI document (JSON) – use it to regenerate this file or the client | Bearer | – | 200 | 302 without token | called: 200 |
| `GET` | `/api/v1/swagger.json` | Listed as a path in the spec and in the repo docs, but **404** on 1.5.2 – use `/api/v1/scheme` | Bearer | – | – | 404 | called: 404 |

Other auth back ends (LDAP, OAuth2, OpenID, SAML2) have their own login flows; with them, create a
long-lived access token in the UI (Settings → Keys) or with `POST /api/v1/user/accessTokens?title=...`.

## Spec vs server

The server image `vkcom/devicehub` 1.5.2 serves `info.version` **1.4.7** – the same spec the client was
generated from (repo commit `fd1eee5`). All 95 operations match; the only difference is the tag order on
9 operations (`admin` listed first), which changes nothing at runtime. Probe it yourself by diffing
`/api/v1/scheme` against `lib/units/api/swagger/api_v1.yaml`.

Behaviour that differs from the spec (seen on 1.5.2):
- `POST /user/devices/{serial}` (`user.add_user_device_v2`) answers **403 "Forbidden (device not changed)"**
  even for a free device: the server reads the serial from the body/query, not the path. Use
  `POST /user/devices` with body `{"serial": ...}` (`user.add_user_device`).
- `POST /user/devices` answers **500** when the caller has no ADB public key registered
  (`req.user.adbKeys` is undefined server-side). Register one with `POST /user/adbPublicKeys` first.
- `GET /devices/fake` is not read-only: it **creates** a fake device every call (admin).
- `POST /user/accessTokens` answers **201** (spec lists 200).
"""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--spec", required=True)
    ap.add_argument("--token")
    ap.add_argument("--observed")
    ap.add_argument("--client-dir", help="devicehub_client/api dir, to verify module names exist")
    a = ap.parse_args()

    spec = load_spec(a.spec, a.token)
    observed = json.loads(Path(a.observed).read_text()) if a.observed else {}
    client_dir = Path(a.client_dir) if a.client_dir else None

    rows, missing = {}, []
    for path, item in spec["paths"].items():
        for m in METHODS:
            op = item.get(m)
            if not op:
                continue
            tags = op.get("tags") or ["default"]
            # the client was generated from a spec listing e.g. ["teams", "admin"]; newer servers list
            # "admin" first for the same ops, so prefer the non-admin tag to name the client module
            tag = snake(next((t for t in tags if t != "admin"), tags[0]))
            fn = snake(op.get("operationId", ""))
            if client_dir and not (client_dir / tag / f"{fn}.py").exists():
                hits = list(client_dir.glob(f"*/{fn}.py"))
                if hits:
                    tag = hits[0].parent.name
                else:
                    missing.append(fn)
            ok, err = codes(op)
            key = f"{m.upper()} {path}"
            seen = observed.get(key)
            rows.setdefault(tag, []).append(
                f"| `{m.upper()}` | `{path}` | {clean(op.get('summary') or op.get('description'))} "
                f"| `{tag}.{fn}` | {params(op, item) or '–'} | {body_fields(spec, op) or '–'} "
                f"| {ok or '–'} | {err or '–'} "
                f"| {'called: ' + ', '.join(map(str, seen)) if seen else 'spec only'} |")

    total = sum(len(v) for v in rows.values())
    print(f"# DeviceHub REST API – all endpoints\n")
    print(f"Generated from the OpenAPI spec (`info.version` {spec['info'].get('version')}, {total} operations) "
          "by `scripts/gen_endpoints.py`. Base path `/api/v1`; every call needs "
          "`Authorization: Bearer <token>`.\n")
    print("Columns: **client** = `devicehub_client.api.<module>.<function>` (call `.sync()` / `.sync_detailed()` "
          "with keyword args; path params by name, query params by snake_case name, JSON body as `body=`). "
          "`*` = required. **Errors** are the codes the spec lists. **Checked** = `called: <codes>` if the "
          "call was made against a live DeviceHub 1.5.2 server and those statuses came back, otherwise "
          "`spec only`. The probe used minimal arguments (required query params left out, devices not "
          "held, fake devices only), so a 4xx in that column shows the endpoint is live and how it "
          "rejects such a call - not that it is broken. Writes other than the device workflow were "
          "not exercised.\n")
    for tag in sorted(rows):
        print(f"\n## {tag}\n")
        print("| Method | Path | What it does | Client | Params | Body | OK | Errors | Checked |")
        print("|---|---|---|---|---|---|---|---|---|")
        print("\n".join(sorted(rows[tag], key=lambda r: r.split("|")[2])))
    print(EXTRAS)
    if missing:
        print(f"\n> Not found in client package: {', '.join(missing)}", file=sys.stderr)


if __name__ == "__main__":
    main()
