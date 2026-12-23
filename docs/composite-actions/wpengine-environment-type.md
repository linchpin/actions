---
title: wpengine-environment-type
---

Writes `WP_ENVIRONMENT_TYPE` = `development` into a WP Engine dev's
`wp-config.php`, so the [safety-net](safety-net.md) action can install there.
A WP Engine files copy, the first half of the nightly sync on WP Engine,
regenerates `wp-config.php` without the constant, and the server then says it
is production. [deploy.yml](../workflows/deploy.md) runs it before Safety Net
when `safety_net` is `true` and `HOST` is `wpengine`.

## Checks

It writes only when all three agree, and fails the deploy, writing nothing,
otherwise:

1. **The deploy is to `development`,** in any case.
2. **The server is `install-name`:** WP Engine's `WPENGINE_ACCOUNT` on the
   server equals it.
3. **WP Engine calls it a development environment,** as api.linchpin.com's
   `GET /maintenance/hosts/wpengine/installs/{name}` answers. WP Engine's server
   cannot say (`WPENGINE_SITES_ENVIRONMENT` is `unspecified` on every install),
   so this is the check that keeps it off production.

A server that already says `development` is left alone, and the api is not
asked.

## PHP notices

On a development install, whether it already said `development` or was just
set, it also writes `WP_DEBUG_DISPLAY` = `false` into `wp-config.php`. With no
`WP_DEBUG` defined and the environment type `development`, WordPress turns
`WP_DEBUG` on, and display defaults to on, so every PHP notice and deprecation
printed on the page. Errors still reach the server's error log.

- **A value already there stays.** When `wp-config.php` defines
  `WP_DEBUG_DISPLAY`, true or false, it is left as it is.
- **It works on a site that errors.** `wp config` reads and writes
  `wp-config.php` without loading WordPress.
- **A failed write warns.** Display is cosmetic, so the deploy carries on.

## Inputs

| Input | Required | Description |
| --- | --- | --- |
| `environment` | yes | The environment being deployed |
| `install-name` | yes | The WP Engine install: the SSH user, and `<install>.ssh.wpengine.net` |
| `ssh-key` | yes | Private key for the WP Engine SSH gateway |
| `client-id` | yes | api.linchpin.com client with `deployments:write` or `maintenance:read`: `deploy.yml` passes `DEPLOYMENTS_API_CLIENT_ID` |
| `client-secret` | yes | That client's secret |
| `header-secret` | no | Sent as the `X-Linchpin-Deploy` header, which marks the call as a deploy's: `deploy.yml` passes `DEPLOYMENTS_API_HEADER_SECRET` |
| `api-url` | no | api.linchpin.com's API base. Default `https://api.linchpin.com/api/v1` |

## Source

[`action.yml`](https://github.com/linchpin/actions/blob/main/actions/wpengine-environment-type/action.yml), [`wpengine-environment-type.sh`](https://github.com/linchpin/actions/blob/main/actions/wpengine-environment-type/wpengine-environment-type.sh)
