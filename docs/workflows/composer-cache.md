---
title: composer-cache.yml
---

Saves the Composer download cache on the default branch, where a release deploy can restore it. Without it, every production deploy builds with an empty cache and downloads each locked package again.

## Why it exists

A cache belongs to the ref that saved it, and a workflow run can restore only from its own ref or the default branch. A production deploy runs on its release tag, a new ref every time. [build.yml](build.md) saves a cache there that no later run can read, so each release starts empty. Downloading every locked package at once is a burst, and packagist.linchpin.com, which answers each download through WordPress, can reply HTTP 429.

This workflow saves the cache under the key [setup-wp-php](../composite-actions/setup-wp-php.md) looks up in the deploy. The deploy then restores it exactly, or falls back to the newest one and downloads only what changed.

## Example

[rolling-maintenance.yml](rolling-maintenance.md) already calls it on a push to the default branch that changed `composer.lock`. A repository without rolling maintenance calls it directly:

```yaml
name: Composer cache
on:
  push:
    branches: [main]
    paths: [composer.lock]

permissions:
  contents: read

jobs:
  cache:
    uses: linchpin/actions/.github/workflows/composer-cache.yml@v4
    secrets:
      PACKAGIST_COMPOSER_AUTH_JSON: ${{ secrets.PACKAGIST_COMPOSER_AUTH_JSON }}
```

## How it works

1. Checks out the pushed commit.
2. Runs setup-wp-php with `--download-only`, which fills Composer's download cache and installs nothing into `vendor/`.
3. setup-wp-php saves the cache under `composer-<os>-php<version>-<hash of composer.lock>`, scoped to the default branch.

## Behaviour notes

- **The key must match the deploy's.** It is built from the runner's OS, the PHP version and `composer.lock`, so use the PHP version and runner the deploy builds with. Both default as build.yml's do: `vars.PHP_VERSION` and `vars.RUNNER`. Caches do not cross between GitHub-hosted runners and Blacksmith or Depot.
- **No PHP version, no job.** With neither `php_version` nor `vars.PHP_VERSION` set, the key could not match, so the job is skipped.
- **Only the default branch helps.** A cache saved on any other branch is invisible to a release tag.

## Inputs

<!-- wp:docspress/fields {"title":"Inputs","fields":[{"name":"php_version","type":"string","required":false,"defaultValue":"","description":"PHP version. Must be the one the deploy builds with: defaults to vars.PHP_VERSION, as build.yml does","values":"","deprecated":false},{"name":"working_directory","type":"string","required":false,"defaultValue":".","description":"Directory containing composer.json and composer.lock","values":"","deprecated":false},{"name":"runner","type":"string","required":false,"defaultValue":"","description":"Runner label. Must be the deploy's: caches do not cross between GitHub-hosted runners and Blacksmith or Depot. Defaults to vars.RUNNER, then ubuntu-latest","values":"","deprecated":false}],"searchable":false,"compact":false} /-->

## Secrets

Declared secrets can be passed one by one or with `secrets: inherit`.

<!-- wp:docspress/fields {"title":"Secrets","fields":[{"name":"PACKAGIST_COMPOSER_AUTH_JSON","type":"string","required":false,"defaultValue":"","description":"auth.json for packagist.linchpin.com (passed via COMPOSER_AUTH; needed to download private packages)","values":"","deprecated":false}],"searchable":false,"compact":false} /-->

## Permissions

| Job | `GITHUB_TOKEN` permissions |
| --- | --- |
| `save` | `contents: read` |

## Source

[`.github/workflows/composer-cache.yml`](https://github.com/linchpin/actions/blob/main/.github/workflows/composer-cache.yml)
