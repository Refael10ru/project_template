# DeviceHub REST API – all endpoints

Generated from the OpenAPI spec (`info.version` 1.4.7, 95 operations) by `scripts/gen_endpoints.py`. Base path `/api/v1`; every call needs `Authorization: Bearer <token>`.

Columns: **client** = `devicehub_client.api.<module>.<function>` (call `.sync()` / `.sync_detailed()` with keyword args; path params by name, query params by snake_case name, JSON body as `body=`). `*` = required. **Errors** are the codes the spec lists. **Checked** = `called: <codes>` if the call was made against a live DeviceHub 1.5.2 server and those statuses came back, otherwise `spec only`. The probe used minimal arguments (required query params left out, devices not held, fake devices only), so a 4xx in that column shows the endpoint is live and how it rejects such a call - not that it is broken. Writes other than the device workflow were not exercised.


## admin

| Method | Path | What it does | Client | Params | Body | OK | Errors | Checked |
|---|---|---|---|---|---|---|---|---|
| `PUT` | `/devices/groups/{id}` | Adds devices into an origin group | `admin.add_origin_group_devices` | `id`*, `fields` (query) | `serials` | 200 | 400, 401, 403, 404, 500, 503, 504 | spec only |
| `DELETE` | `/devices/groups/{id}` | Removes devices from an origin group | `admin.remove_origin_group_devices` | `id`*, `fields` (query) | `serials` | 200 | 400, 401, 403, 404, 500, 503, 504 | spec only |
| `PUT` | `/devices/{serial}/adbPort` | Renews adb port for device | `admin.renew_adb_port` | `serial`* | – | 200 | 400, 401, 404, 500, 503, 504 | spec only |
| `PUT` | `/devices/{serial}/groups/{id}` | Adds a device into an origin group | `admin.add_origin_group_device` | `serial`*, `id`* | – | 200 | 400, 401, 403, 404, 500, 503, 504 | spec only |
| `DELETE` | `/devices/{serial}/groups/{id}` | Removes a device from an origin group | `admin.remove_origin_group_device` | `serial`*, `id`* | – | 200 | 400, 401, 403, 404, 500, 503, 504 | spec only |
| `GET` | `/devices/{serial}/groups` | Gets the groups to which the device belongs | `admin.get_device_groups` | `serial`*, `fields` (query) | – | 200 | 401, 404, 500 | called: 404 |
| `PUT` | `/devices/{serial}/updateStorageInfo` | update device storage info | `admin.update_storage_info` | `serial`*, `place` (query), `storageId` (query), `adbPort` (query) | – | 200 | 400, 401, 404, 500, 503, 504 | spec only |
| `POST` | `/devices/{serial}/use` | Use device by specified user. | `admin.use_device_by_user` | `serial`* | `email`* | 200 | 401, 404, 500 | spec only |
| `PUT` | `/devices/{serial}` | Adds device information | `admin.put_device_by_serial` | `serial`* | `note`, `status` | 200 | 400, 401, 404, 500, 503, 504 | spec only |
| `DELETE` | `/devices/{serial}` | Removes a device | `admin.delete_device` | `serial`*, `present` (query), `booked` (query), `annotated` (query), `controlled` (query) | – | 200 | 401, 404, 500, 503 | spec only |
| `DELETE` | `/devices` | Removes devices | `admin.delete_devices` | `present` (query), `booked` (query), `annotated` (query), `controlled` (query) | `serials` | 200 | 401, 404, 500, 503 | spec only |
| `PUT` | `/users/alertMessage` | Updates the users alert message | `admin.update_users_alert_message` | – | `activation`, `data`, `level` | 200 | 400, 401, 500 | spec only |
| `POST` | `/users/grantAdmin/{email}` | Gets users | `admin.grant_admin` | `email`* | – | 200 | 401, 403, 500 | spec only |
| `PUT` | `/users/groupsQuotas` | Updates the default groups quotas of users | `admin.update_default_user_groups_quotas` | `number` (query), `duration` (query), `repetitions` (query) | – | 200 | 401, 500, 503 | spec only |
| `DELETE` | `/users/revokeAdmin/{email}` | Gets users | `admin.revoke_admin` | `email`* | – | 200 | 401, 403, 500 | spec only |
| `POST` | `/users/service/{email}` | Creates a serviceUser | `admin.create_service_user` | `email`*, `name`* (query), `admin` (query), `secret`* (query) | – | 201 | 400, 401, 403, 500 | spec only |
| `GET` | `/users/{email}/accessTokens/{id}` | Gets an access token of a user | `admin.get_user_access_token` | `email`*, `id`* | – | 200 | 401, 404, 500 | called: 404 |
| `DELETE` | `/users/{email}/accessTokens/{id}` | Removes an access token of a user | `admin.delete_user_access_token` | `email`*, `id`* | – | 200 | 401, 404, 500 | spec only |
| `GET` | `/users/{email}/accessTokens` | Gets the access tokens of a user | `admin.get_user_access_tokens_v2` | `email`* | – | 200 | 401, 404, 500 | called: 200 |
| `POST` | `/users/{email}/accessTokens` | Create an access token for a user | `admin.create_user_access_token` | `email`*, `title`* (query) | – | 200 | 401, 404, 500 | spec only |
| `DELETE` | `/users/{email}/accessTokens` | Remove the access tokens of a user | `admin.delete_user_access_tokens` | `email`* | – | 200 | 401, 404, 500 | spec only |
| `POST` | `/users/{email}/devices/{serial}/remoteConnect` | Allows to remotely connect to a device controlled by a user | `admin.remote_connect_user_device` | `email`*, `serial`* | – | 200 | 401, 403, 404, 500, 504 | spec only |
| `DELETE` | `/users/{email}/devices/{serial}/remoteConnect` | Forbids to remotely connect to a device controlled by a user | `admin.remote_disconnect_user_device` | `email`*, `serial`* | – | 200 | 401, 403, 404, 500, 504 | spec only |
| `GET` | `/users/{email}/devices/{serial}` | Gets a device controlled by a user | `admin.get_user_device` | `email`*, `serial`*, `fields` (query) | – | 200 | 401, 403, 404, 500 | called: 403 |
| `POST` | `/users/{email}/devices/{serial}` | Places a device under user control | `admin.add_user_device_v3` | `email`*, `serial`*, `timeout`* (query) | – | 200 | 401, 403, 404, 500, 504 | spec only |
| `DELETE` | `/users/{email}/devices/{serial}` | Remove a device from the user control | `admin.delete_user_device` | `email`*, `serial`* | – | 200 | 401, 403, 404, 500, 504 | spec only |
| `GET` | `/users/{email}/devices` | Gets the devices controlled by a user | `admin.get_user_devices_v2` | `email`*, `fields` (query) | – | 200 | 401, 404, 500 | called: 200 |
| `PUT` | `/users/{email}/groupsQuotas` | Updates the groups quotas of a user | `admin.update_user_groups_quotas` | `email`*, `number` (query), `duration` (query), `repetitions` (query) | – | 200 | 400, 401, 404, 500, 503 | spec only |
| `POST` | `/users/{email}` | Creates a user | `admin.create_user` | `email`*, `name`* (query) | – | 201 | 401, 403, 500 | spec only |
| `DELETE` | `/users/{email}` | Removes a user | `admin.delete_user` | `email`*, `groupOwner` (query) | – | 200 | 401, 403, 404, 500, 503 | spec only |
| `DELETE` | `/users` | Removes users | `admin.delete_users` | `groupOwner` (query) | `emails` | 200 | 401, 403, 404, 500, 503 | spec only |

## autotests

| Method | Path | What it does | Client | Params | Body | OK | Errors | Checked |
|---|---|---|---|---|---|---|---|---|
| `POST` | `/autotests/install/{serial}` | install apk on device by serial | `autotests.install_on_device` | `serial`* | `installFlags`, `url`* | 200 | 401, 403, 404, 500, 504 | spec only |
| `POST` | `/autotests/useDevice` | Use device and remote controll it in one method | `autotests.use_and_connect_device` | – | `serial`*, `title` | 200 | 401, 404, 500 | called: 504 |
| `GET` | `/autotests/{id}/addDevices/` | Add devices for autotests group | `autotests.add_devices` | `id`*, `amount`* (query), `need_amount` (query), `abi` (query), `sdk` (query), `model` (query), `type` (query), `version` (query) | – | 200 | 401, 404, 500 | called: 400 |
| `GET` | `/autotests` | Get devices for autotests run | `autotests.capture_devices` | `timeout`* (query), `amount`* (query), `need_amount` (query), `abi` (query), `sdk` (query), `model` (query), `type` (query), `version` (query), `run`* (query) | – | 200 | 401, 404, 500 | called: 400 |
| `DELETE` | `/autotests` | delete autotests run data | `autotests.free_devices` | `group`* (query) | – | 200 | 401, 404, 500 | spec only |

## devices

| Method | Path | What it does | Client | Params | Body | OK | Errors | Checked |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/devices/adbRange` | AdbRange | `devices.get_adb_range` | – | – | 200 | 401, 500 | called: 200 |
| `GET` | `/devices/fake` | Device List | `devices.generate_fake_device` | `number` (query) | – | 200 | 401, 500 | called: 200 |
| `GET` | `/devices/{serial}/bookings` | Gets the bookings to which the device belongs | `devices.get_device_bookings` | `serial`*, `fields` (query) | – | 200 | 401, 404, 500 | called: 404 |
| `GET` | `/devices/{serial}` | Device Information | `devices.get_device_by_serial` | `serial`*, `fields` (query) | – | 200 | – | called: 200 |
| `GET` | `/devices` | Device List | `devices.get_devices` | `target` (query), `fields` (query) | – | 200 | 401, 500 | called: 200 |

## groups

| Method | Path | What it does | Client | Params | Body | OK | Errors | Checked |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/groups/{id}/devices/{serial}` | Gets a device of a group | `groups.get_group_device` | `id`*, `serial`*, `fields` (query) | – | 200 | 401, 404, 500 | called: 200 |
| `PUT` | `/groups/{id}/devices/{serial}` | Adds a device into a transient group | `groups.add_group_device` | `id`*, `serial`* | – | 200 | 409, 400, 401, 403, 404, 500, 503 | spec only |
| `DELETE` | `/groups/{id}/devices/{serial}` | Removes a device from a transient group | `groups.remove_group_device` | `id`*, `serial`* | – | 200 | 400, 401, 404, 500, 503 | spec only |
| `GET` | `/groups/{id}/devices` | Gets the devices of a group | `groups.get_group_devices` | `id`*, `bookable` (query), `fields` (query) | – | 200 | 400, 401, 404, 500 | called: 200 |
| `PUT` | `/groups/{id}/devices` | Adds devices into a transient group | `groups.add_group_devices` | `id`* | `serials` | 200 | 409, 400, 401, 403, 404, 500, 503 | spec only |
| `DELETE` | `/groups/{id}/devices` | Removes devices from a transient group | `groups.remove_group_devices` | `id`* | `serials` | 200 | 400, 401, 404, 500, 503 | spec only |
| `PUT` | `/groups/{id}/moderators/{email}` | Adds a user as a moderator to a group | `groups.add_group_moderator` | `id`*, `email`* | – | 200 | 401, 403, 404, 500, 503 | spec only |
| `DELETE` | `/groups/{id}/moderators/{email}` | Removes a user as a moderator from a group | `groups.remove_group_moderator` | `id`*, `email`* | – | 200 | 401, 403, 404, 500, 503 | spec only |
| `GET` | `/groups/{id}/users/{email}` | Gets a user of a group | `groups.get_group_user` | `id`*, `email`*, `fields` (query) | – | 200 | 401, 404, 500 | called: 200 |
| `PUT` | `/groups/{id}/users/{email}` | Adds a user into a group | `groups.add_group_user` | `id`*, `email`* | – | 200 | 401, 404, 500, 503 | spec only |
| `DELETE` | `/groups/{id}/users/{email}` | Removes a user from a group | `groups.remove_group_user` | `id`*, `email`* | – | 200 | 401, 403, 404, 500, 503 | spec only |
| `GET` | `/groups/{id}/users` | Gets the users of a group | `groups.get_group_users` | `id`*, `fields` (query) | – | 200 | 401, 404, 500 | called: 200 |
| `PUT` | `/groups/{id}/users` | Adds users into a group | `groups.add_group_users` | `id`* | `emails` | 200 | 401, 404, 500, 503 | spec only |
| `DELETE` | `/groups/{id}/users` | Removes users from a group | `groups.remove_group_users` | `id`* | `emails` | 200 | 401, 403, 404, 500, 503 | spec only |
| `GET` | `/groups/{id}` | Gets a group | `groups.get_group` | `id`*, `fields` (query) | – | 200 | 401, 404, 500 | called: 200 |
| `PUT` | `/groups/{id}` | Updates a group | `groups.update_group` | `id`* | `name`, `startTime`, `stopTime`, `class`, `repetitions`, `state` | 200 | 409, 400, 401, 403, 404, 500, 503 | spec only |
| `DELETE` | `/groups/{id}` | Removes a group | `groups.delete_group` | `id`* | – | 200 | 401, 403, 404, 500, 503 | spec only |
| `GET` | `/groups` | Gets groups | `groups.get_groups` | `fields` (query), `owner` (query) | – | 200 | 401, 500 | called: 200 |
| `POST` | `/groups` | Creates a group | `groups.create_group` | – | `name`, `startTime`, `stopTime`, `class`, `repetitions`, `state` | 201 | 400, 401, 500 | spec only |
| `DELETE` | `/groups` | Removes groups | `groups.delete_groups` | – | `ids` | 200 | 401, 403, 404, 500, 503 | spec only |

## stats

| Method | Path | What it does | Client | Params | Body | OK | Errors | Checked |
|---|---|---|---|---|---|---|---|---|
| `POST` | `/stats` | Write action to stats | `stats.write_stats` | – | `serial`*, `action`* | 200 | 401, 404, 500 | spec only |

## teams

| Method | Path | What it does | Client | Params | Body | OK | Errors | Checked |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/groups/{id}/teams` | Get group teams | `teams.get_groups_teams` | `id`* | – | 200 | 401, 500 | called: 200 |
| `DELETE` | `/team/{id}/delete` | Delete team by id | `teams.delete_team` | `id`* | – | 200 | 401, 404, 500 | spec only |
| `DELETE` | `/team/{id}/group/{group}` | remove group from team | `teams.remove_group_from_team` | `id`*, `group`* | – | 200 | 401, 500 | spec only |
| `DELETE` | `/team/{id}/user/{email}` | remove user from team | `teams.remove_user_from_team` | `id`*, `email`* | – | 200 | 401, 500 | spec only |
| `GET` | `/team/{id}` | Get team info by id | `teams.get_team_by_id` | `id`* | – | 200 | 401, 404, 500 | called: 400 |
| `POST` | `/team/{id}` | Update team with users or groups | `teams.update_team` | `id`* | `name`, `users`, `groups` | 200 | 401, 400, 500 | spec only |
| `DELETE` | `/team/{id}` | Remove users or groups from team | `teams.remove_from_team` | `id`* | `name`, `users`, `groups` | 200 | 401, 400, 500 | spec only |
| `POST` | `/team` | Create team | `teams.create_team` | – | `name`, `users`, `groups` | 200 | 401, 500 | spec only |
| `GET` | `/teams` | Get all teams | `teams.get_teams` | – | – | 200 | 401, 500 | called: 200 |
| `GET` | `/user/{email}/teams` | Get user teams | `teams.get_user_teams` | `email`* | – | 200 | 401, 500 | called: 200 |

## user

| Method | Path | What it does | Client | Params | Body | OK | Errors | Checked |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/devices/{serial}/owner` | Gets the group owner of a device | `user.get_device_owner` | `serial`* | – | 200 | 404, 500 | called: 200 |
| `GET` | `/devices/{serial}/size` | Gets the size of a device | `user.get_device_size` | `serial`* | – | 200 | 404, 500 | called: 200 |
| `GET` | `/devices/{serial}/type` | Gets the type of a device | `user.get_device_type` | `serial`* | – | 200 | 404, 500 | called: 200 |
| `POST` | `/user/accessTokens/byTitle` | Obtains an access token by its title from an authorized user | `user.get_access_token_by_title` | – | `title`* | 200 | 401, 404, 500 | spec only |
| `GET` | `/user/accessTokens/{id}` | Gets an access token | `user.get_access_token` | `id`* | – | 200 | 401, 404, 500 | called: 404 |
| `DELETE` | `/user/accessTokens/{id}` | Removes an access token | `user.delete_access_token` | `id`* | – | 200 | 401, 404, 500 | spec only |
| `GET` | `/user/accessTokens` | Access Tokens | `user.get_user_access_tokens` | – | – | 200 | – | called: 200 |
| `POST` | `/user/accessTokens` | Create an access token | `user.create_access_token` | `title`* (query) | – | 201 | 401, 500 | called: 201 |
| `DELETE` | `/user/accessTokens` | Removes your access tokens | `user.delete_access_tokens` | – | – | 200 | 401, 500 | spec only |
| `POST` | `/user/adbPublicKeys` | Adb public keys | `user.add_adb_public_key` | – | `publickey`*, `title` | 200 | – | called: 200 |
| `DELETE` | `/user/adbPublicKeys` | Remove adb public key | `user.remove_adb_public_key` | – | `fingerprint` | 200 | – | spec only |
| `POST` | `/user/devices/{serial}/remoteConnect` | Remote Connect | `user.remote_connect_user_device_by_serial` | `serial`* | – | 200 | 401, 403, 404, 500, 504 | called: 403 |
| `DELETE` | `/user/devices/{serial}/remoteConnect` | Remote Disconnect | `user.remote_disconnect_user_device_by_serial` | `serial`* | – | 200 | 401, 403, 404, 500, 504 | called: 403 |
| `GET` | `/user/devices/{serial}` | User Device | `user.get_user_device_by_serial` | `serial`*, `fields` (query) | – | 200 | 401, 403, 404, 500 | called: 403 |
| `POST` | `/user/devices/{serial}` | Places a device under user control | `user.add_user_device_v2` | `serial`*, `timeout` (query) | – | 200 | 401, 403, 404, 500, 504 | called: 403 |
| `DELETE` | `/user/devices/{serial}` | Delete User Device | `user.delete_user_device_by_serial` | `serial`* | – | 200 | 401, 403, 404, 500, 504 | called: 403 |
| `GET` | `/user/devices` | User Devices | `user.get_user_devices` | `fields` (query) | – | 200 | 401, 500 | called: 200 |
| `POST` | `/user/devices` | Add a device to a user | `user.add_user_device` | – | `serial`*, `timeout` | 200 | 401, 403, 404, 500, 504 | called: 504 |
| `GET` | `/user/fullAccessTokens` | Gets your access tokens | `user.get_access_tokens` | – | – | 200 | 401, 500 | called: 200 |
| `GET` | `/user` | User Profile | `user.get_user` | – | – | 200 | – | called: 200 |

## users

| Method | Path | What it does | Client | Params | Body | OK | Errors | Checked |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/users/alertMessage` | Gets the users alert message | `users.get_users_alert_message` | `fields` (query) | – | 200 | 401, 500 | called: 200 |
| `GET` | `/users/{email}` | Gets a user | `users.get_user_by_email` | `email`*, `fields` (query) | – | 200 | 401, 404, 500 | called: 200 |
| `GET` | `/users` | Gets users | `users.get_users` | `fields` (query) | – | 200 | 401, 500 | called: 200 |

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
