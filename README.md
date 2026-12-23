# Linchpin Shared Project Configs

An open source collection of Linchpin's configs. Primarily used for [Renovate bot](https://github.com/marketplace/renovate) and shared workflows. While there are some aspects of this repo that are specific to [Linchpin](https://linchpin.com) and our build process, other organizations can take advantage of them if they want to use them.

![license](https://img.shields.io/github/license/linchpin/actions) ![version](https://img.shields.io/badge/version-v4-black)

## Major Differences in v4 of the GitHub Reusable Workflows

v4 is a ground-up rework of the build/deploy pipeline. The full
previous/next story — including the v3 bugs it fixes and the caller migration
steps — lives in **[docs/MIGRATION-v3-to-v4.md](docs/MIGRATION-v3-to-v4.md)**.
The headlines:

- **Release-please publishes; the deploy builds and archives.** release-please
  publishes each GitHub release directly (no draft step). The production deploy
  (`deploy.yml` with `build_for_release`) builds the project, deploys it, and
  attaches the deploy-ready `release.zip` to that release. `deploy.yml` also
  accepts a `release_tag` input that downloads an already-attached asset and
  deploys it without rebuilding — an instant **rollback**: dispatch a deploy
  with a previous tag.
- **One build job instead of five.** Composer, theme and plugin builds run
  serially in one job with working caches (Composer keyed on composer.lock,
  npm via setup-node). The v3 artifact-reshuffle job is gone.
- **Composite actions instead of runtime wget.** Scripts that v3 fetched from
  a branch at run time now ship inside [`actions/`](actions/) composite
  actions (`setup-wp-php`, `build-release`, `deploy-pressable`,
  `update-readme`) — the ref you pin is the code that runs.
- **One PR lint workflow.** `lint.yml` replaces phplint + phpcs + phpcbf with
  a single cached job: syntax lint (any PHP version), phpcs on changed files
  with inline annotations, optional PHPStan.
- **Deploys verify themselves.** A post-deploy health check gates the GitHub
  deployment status; maintenance mode is opt-in; bookkeeping jobs became
  steps.
- **Symlinked folders are left alone.** Plugins a managed host serves from its
  own storage (Pressable links `jetpack` and `woocommerce` into `wp-content`) are
  detected and skipped instead of being rsynced over, and a project can declare
  additional off-limits paths with `PROTECTED_PATHS`. See
  [Symlinked and host-managed folders](#symlinked-and-host-managed-folders).
- **Least-privilege permissions** declared in every workflow, and secrets are
  passed via env (no auth.json on disk).

### Versioning

v3 was a moving branch. v4 will GA as an immutable `v4.0.0` tag with a moving
`v4` major tag (see the migration doc for the plan). Until GA, `@v4`
references the development branch while `linchpin/linchpin.com` validates it.

## GitHub Secrets and Variables

Below is a list of standard secrets and variables used in Linchpin's shared workflows.

### Secrets

To learn more [about secrets](https://docs.github.com/en/actions/security-for-github-actions/security-guides/using-secrets-in-github-actions) in your workflows please see GitHub's documentation.

| Key                          | Default | Description                                                                             |
| ---------------------------- | ------- | --------------------------------------------------------------------------------------- |
| SSH_KEY                      |         | The SSH key used to interact w/ the remote environment                                  |
| SSH_USER                     |         | The SSH user used to interact w/ the remote environment                                 |
| SSH_PASS                     |         | The SSH pass for environments that cannot support SSH Keys (Cloudways Autonomous)       |
| SSH_HOST                     |         | The SSH IP or Host Name                                                                 |
| PACKAGIST_COMPOSER_AUTH_JSON |         | auth.json contents for packagist.linchpin.com (v4 passes this via the COMPOSER_AUTH env) |
| NPM_READ_TOKEN               |         | Read-only npmjs.com token, so the build can install private `@linchpinagency` packages    |
| PRESSABLE_API_CLIENT_ID      |         | Pressable API client (maintenance mode, backups)                                        |
| PRESSABLE_API_CLIENT_SECRET  |         | Pressable API secret                                                                    |
| MANTLE_API_BEARER            |         | Mantle API token used by the backup-and-continue deploy flow                            |
| DEPLOYMENTS_API_CLIENT_ID    |         | api.linchpin.com client with `deployments:write`; deploy.yml reports each deploy to the deployment log with it (organization secret) |
| DEPLOYMENTS_API_CLIENT_SECRET |        | That client's secret                                                                    |
| DEPLOYMENTS_API_HEADER_SECRET |        | Sent to api.linchpin.com as the `X-Linchpin-Deploy` header, which marks the call as a deploy's (organization secret) |
| GH_BOT_TOKEN                 |         | Bot token update-readme.yml pushes the README commit onto the release branch with       |
| SATISPRESS_USER              |         | Private Packagist auth, used only by the `REMOTE_PLUGIN_INSTALL` reconcile               |
| SATISPRESS_PASSWORD          |         | Private Packagist auth, used only by the `REMOTE_PLUGIN_INSTALL` reconcile               |
| QA_SCHEMA_TOKEN              |         | Reads linchpin/automated-testing so qa-guard.yml can validate against the one QA schema  |
| QA_API_TOKEN                 |         | Per-project bearer token used by qa-run.yml to trigger and read runs on the QA platform   |

### Variables

To learn more [about variables](https://docs.github.com/en/actions/writing-workflows/choosing-what-your-workflow-does/store-information-in-variables) in your workflows please see GitHub's documentation.

| Key                   | Default | Description                                                                              |
| --------------------- | ------- | ---------------------------------------------------------------------------------------- |
| HOST                  |         | The host of the project, one of `pressable`, `wpengine`, `cloudways`                     |
| SITE_URL              |         | The url of the site including https:// (also used by the v4 post-deploy health check)    |
| SITE_ID               |         | When using **Pressable** this is how we reference a site                                 |
| INSTALL_NAME          |         | Install name when project is hosted on WP Engine                                         |
| DEPLOYMENT_AUTH_TYPE  | key     | Cloudways SSH auth type: `key` or `pass` (Cloudways Autonomous)                          |
| REMOTE_PLUGIN_INSTALL | false   | Install third-party plugins/themes on the server from `composer.lock` via WP-CLI instead of shipping them — see [below](#remote-plugin-install-composer-on-the-server) |
| BRANCH                | staging | The default branch associated with the environment                                       |
| PHP_VERSION           |         | PHP version used for builds and linting (e.g. `8.5`)                                     |
| NODE_VERSION          |         | Node version used for builds (e.g. `24`)                                                 |
| THEMES                |         | A JSON formatted array of themes to build Ex `["linchpin"]`                              |
| PLUGINS               |         | A JSON formatted array of plugins to build Ex `["linchpin-functionality"]`               |
| THEME_USES_COMPOSER   | false   | Do the theme(s) use composer to load dependencies                                        |
| PLUGIN_USES_COMPOSER  | true    | Do the plugin(s) use composer to load dependencies                                       |
| PROTECTED_PATHS       |         | Paths a deploy must never overwrite, relative to `wp-content` — see [below](#symlinked-and-host-managed-folders) |
| RUNNER                | ubuntu-latest | Runner label for every shared workflow job, e.g. `blacksmith-2vcpu-ubuntu-2404` — see [below](#choosing-a-runner) |

> v3's `ENVIRONMENT` and `DEPLOYMENT_PATH` variables are no longer read by
> v4 workflows (deployment paths are composite-action inputs with per-host
> defaults).

## Symlinked and host-managed folders

Managed hosts serve some plugins from platform-owned storage and link them into
the site — on Pressable, `jetpack` and `woocommerce` are usually symlinks inside
`wp-content/plugins` rather than real folders. Syncing a release copy onto such a
path is destructive either way: rsync follows the link and writes **through** it
(so `--delete` prunes files the platform owns), or the link is replaced by a real
directory and the site silently stops receiving platform updates.

**v4 deploys detect this and leave it alone.** Before syncing, the server-side
entrypoint scans `wp-content` and skips anything that is a symlink:

- `plugins/` and `themes/` are synced one folder at a time, so a symlinked child
  is skipped whole.
- `mu-plugins/` is synced as a tree, so symlinked entries become rsync
  `--exclude` rules — without that, `--delete` would remove the host's own
  mu-plugins.
- Every symlink found is printed at the top of the sync log with its target, and
  everything skipped is listed again in a closing summary. A path the release
  actually ships but that was not deployed is annotated as a warning, so it can't
  quietly go missing.

Nothing needs configuring for that — it is on by default. Set `PROTECTED_PATHS`
when a path is a **real folder today** but is still managed outside the repo
(a client installs it from WP admin, another pipeline owns it, a vendor ships it
directly):

```
# Repo or environment variable — any of these forms work
PROTECTED_PATHS = plugins/some-client-managed-plugin, plugins/woocommerce*
PROTECTED_PATHS = ["plugins/some-client-managed-plugin", "themes/legacy"]
PROTECTED_PATHS = plugins/some-client-managed-plugin
                  themes/legacy
```

Paths are relative to `wp-content`, globs are allowed, and a bare name (no
slash) matches that folder wherever it lives — `woocommerce` covers
`plugins/woocommerce`. `#` starts a comment.

A single deploy can override the variable with the `protected_paths` input, and
`preserve_symlinks: false` turns the automatic symlink detection off (only useful
when a deploy is *meant* to replace symlinks with real directories). On
Pressable, `plugins/jetpack` and `plugins/akismet` are always protected — v3
deleted them from the release; v4 keeps them out of the sync and says so in the
log.

## Remote plugin install (Composer on the server)

By default a deploy ships everything: the build resolves Composer, and the release
zip carries every third-party plugin and theme. `REMOTE_PLUGIN_INSTALL=true`
inverts that for the Composer-managed part — the release contains only the
project's own code plus `composer.json`/`composer.lock`, and after the sync the
deploy reconciles the server against the lock with one WP-CLI call per package.

**What actually gets faster.** Not the build — set expectations here. Composer was
never the slow part (its cache is keyed on `composer.lock`); npm theme/plugin
builds dominate, and those still run on the runner because Pressable has no Node.
What shrinks is everything downstream of the build: the release zip, the transfer,
the GitHub release asset kept for rollbacks, the two-zip retention on the server,
and the sync itself — a Renovate bump of one plugin becomes one `wp plugin install`
instead of re-rsyncing the whole tree.

**Why not `composer install` over SSH.** Pressable's Composer guide documents an
"SSH build" that runs `composer install` in the container. This repo deliberately
does not do that: managed containers cap a single exec at ~300s (Pressable's own
troubleshooting table lists *"CLI job killed around 300 s — container exec
timeout"*), which a cold Composer install for a WooCommerce-scale project does not
reliably fit inside — and it would die mid-write with maintenance mode already on.
One short WP-CLI call per package stays far inside the cap, keeps Composer and
registry credentials off the server entirely, and leaves resolution on the runner.

**The lock is the source of truth, in both directions.** A package whose installed
version differs from the lock is reinstalled *at the locked version*, so deploying
an older `release_tag` downgrades third-party plugins instead of leaving them ahead
of the code. (v3 compared with `version_compare` and only ever upgraded, which
silently made rollbacks a no-op for everything Composer managed.)

**It respects `PROTECTED_PATHS` and symlinks.** Composer's `installer-paths` would
happily delete a platform symlink and drop a real directory in its place, and
WP-CLI would too — so every package is checked against the server's symlinks and
your protected paths before anything is installed. Note the skeleton in Pressable's
guide lists `wpackagist-plugin/woocommerce` in `require`; on a site where Pressable
symlinks WooCommerce, that package is skipped and logged rather than fighting the
platform.

```
REMOTE_PLUGIN_INSTALL = true
SATISPRESS_USER / SATISPRESS_PASSWORD   # only if you pull from packagist.linchpin.com
```

Requirements and caveats:

- **Per-plugin autoloaders only.** This mode skips the root Composer install, so
  there is no root `vendor/` in the release and nothing creates one on the server.
  That matches the layout Pressable's guide recommends (each plugin requires its
  own `vendor/autoload.php`). A project that depends on a *root* autoloader should
  not enable it.
- **Packages need a dist archive.** A source-only requirement (typically a `dev-*`
  VCS branch) has no zip for WP-CLI to install, so `build-release` keeps those in
  the release and they arrive over rsync as before. This is automatic.
- **New packages install inactive.** Nothing is activated for you — the run logs a
  warning listing them; activate via `post_deploy_command: wp plugin activate <slug>`.
- **Consider `maintenance_mode: true`.** `wp plugin install --force` replaces a
  plugin directory in place, so an updated plugin is briefly absent.
- **Key auth only.** Cloudways Autonomous (`DEPLOYMENT_AUTH_TYPE=pass`) is not
  supported and the deploy fails loudly rather than skipping the reconcile.

## Safety Net on development

A dev site that production is copied onto every night (Sisyphus's rolling
maintenance) holds real customers, API keys and an SMTP login. `safety_net: true`
on a **development** deploy installs [our Safety Net release](https://github.com/linchpin/safety-net/releases)
and has it scrub that copy before the deploy ships anything:

```yaml
jobs:
  deploy:
    uses: linchpin/actions/.github/workflows/deploy.yml@v4
    secrets: inherit
    with:
      environment: development
      safety_net: true
```

1. **It refuses anything but development.** The deploy fails, before anything is
   recorded, for any other `environment` or with `do_backup`. Then the action asks
   the server itself, and refuses unless `wp_get_environment_type()` is
   `development`.
2. **It installs Safety Net as an mu-plugin:** `mu-plugins/safety-net/`, from
   `safety-net.zip` on the `safety_net_version` release (`1.12.0` by default), and
   `mu-plugins/safety-net-loader.php`. An mu-plugin, because the nightly sync
   replaces the active plugins list with production's. The loader loads Safety Net
   only while the environment type is `development`, so the files do nothing on
   any other site they are copied to.
3. **It loads every site** (each subsite of a multisite) with WP-CLI, which is
   what runs Safety Net's scrub, and fails the deploy unless every site reports
   its options scrubbed, plugins deactivated, users and orders deleted,
   transients deleted and emails blocked. The step summary lists each site.
4. **Then the code deploys,** with both paths protected, since `mu-plugins/` is
   synced with `--delete`.

Between deploys the files stay put: a sync copies the database and uploads, not
code, so the first request after the next sync runs the scrub again.

- **Not `REMOTE_PLUGIN_INSTALL`.** Safety Net is never in a project's
  `composer.lock` and never ships in a release; nothing else installs it.
- **Never `--skip-plugins`.** Safety Net runs as WordPress loads, while WP-CLI's
  `--skip-plugins` still hides the active plugins list, so a first run under it
  deactivates nothing and records the step as done.
- **Turning it off** stops the install and the protection, so the next deploy
  that ships `mu-plugins/` removes it.
- **Key auth only**, as for the remote plugin install.

## GitHub Reusable Workflows

Linchpin WordPress projects use [Release Please](https://github.com/googleapis/release-please-action) with [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) to create releases.

| File                                                        | Description                                                                                                  |
| ----------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ |
| [build.yml](.github/workflows/build.yml)                   | Single-job project build producing a deploy-ready `release` artifact; optionally archives it on a GitHub release as a rollback asset |
| [deploy.yml](.github/workflows/deploy.yml)                 | Deploys a fresh build (staging), builds + deploys + archives a release (production via `build_for_release`), or redeploys a prebuilt asset (rollback via `release_tag`) to Pressable, WP Engine, or Cloudways |
| [deploy-continue.yml](.github/workflows/deploy-continue.yml) | Second half of the backup-and-continue flow — dispatched (via the caller) by Mantle once the Pressable backup completes |
| [lint.yml](.github/workflows/lint.yml)                     | PR lint: PHP syntax (`lint_paths`), phpcs on changed files via cs2pr, optional PHPStan. Fails when the tools are missing unless `require_tools: false` |
| [php-checks.yml](.github/workflows/php-checks.yml)         | Plugin/package PHP: parse lint, PHPStan, PHPUnit on two runtimes, branch-scoped PHPCS |
| [plugin-check.yml](.github/workflows/plugin-check.yml)     | Build the distributable and run wordpress/plugin-check-action against it |
| [wp-version-checker.yml](.github/workflows/wp-version-checker.yml) | Open an issue when the plugin's `Tested up to` header falls behind WordPress |
| [update-readme.yml](.github/workflows/update-readme.yml)   | Update the project README plugin table from composer.lock                                                      |
| [qa-run.yml](.github/workflows/qa-run.yml)                 | Trigger a QA platform run on deploy, poll it to a terminal state, and fail the job on a red test — the Ghost Inspector replacement |
| [auto-approve-maintenance.yml](.github/workflows/auto-approve-maintenance.yml) | Auto-approve PRs into a `maintenance/*` branch when only allow-listed dependency/config files changed |
| [auto-approve-security-update.yml](.github/workflows/auto-approve-security-update.yml) | Auto-approve PRs from a `security-update/*` branch when only allow-listed dependency/config files changed |
| [composer-cache.yml](.github/workflows/composer-cache.yml) | Saves the Composer download cache on the default branch, so a release deploy restores it instead of downloading every package again |
| [rolling-maintenance.yml](.github/workflows/rolling-maintenance.yml) | Keeps a permanent `maintenance` branch current: brings production in, merges green Renovate PRs into it, merges green Linchpin Governing bumps into production — see [Rolling maintenance](#rolling-maintenance) |
| [snapshots.yml](.github/workflows/snapshots.yml)           | Freezes a tested commit of `maintenance` as `snapshot/YYYY-MM-DD` and opens its PR into production or staging; tidies merged and stale snapshots |
| [maintenance.yml](.github/workflows/maintenance.yml)       | Opens the monthly window: creates `maintenance/YYYY-MM` and the draft PR that Renovate stacks its dependency PRs onto, and flags any older window still open |
| [auto-merge-maintenance.yml](.github/workflows/auto-merge-maintenance.yml) | Cron-driven: auto-merges open Renovate PRs targeting a `maintenance/YYYY-MM` branch, excluding anything labeled `major`. Never touches main/master |
| [check-overrides.yml](.github/workflows/check-overrides.yml) | Report npm `overrides` pins that no longer do anything, optionally tracking them in a single reusable issue     |
| [ci.yml](.github/workflows/ci.yml)                         | This repo's own CI: actionlint + yamllint + zizmor                                                             |
| [qa-guard.yml](.github/workflows/qa-guard.yml)             | PR gate for `qa/` browser tests: validates them against the QA platform's schema, and fails a platform-authored PR that touches anything outside `qa/` |

### Choosing a runner

Every reusable workflow takes a `runner` input. Each job runs on the first of
these that is set: the `runner` input, the `RUNNER` variable (repo, then org),
then `ubuntu-latest`. Setting `RUNNER` on a repo moves all of its shared jobs;
the input overrides it for one caller.

`deploy.yml` also takes `build_runner`, forwarded to `build.yml`, so the build
can be sized separately from the deploy job:

```yaml
jobs:
  deploy:
    uses: linchpin/actions/.github/workflows/deploy.yml@v4
    secrets: inherit
    with:
      environment: staging
      build_runner: blacksmith-4vcpu-ubuntu-2404
```

### Composite Actions

| Action                                          | Description                                                                       |
| ----------------------------------------------- | --------------------------------------------------------------------------------- |
| [setup-wp-php](actions/setup-wp-php)            | PHP via setup-php (extensions, ini-values) + cached Composer install + COMPOSER_AUTH (no auth.json on disk) |
| [build-release](actions/build-release)          | Turn a built tree into a clean release/ dir using the project .distignore          |
| [deploy-pressable](actions/deploy-pressable)    | Upload + symlink-aware sync of a release to Pressable over SSH, maintenance mode, health check |
| [deploy-wpengine](actions/deploy-wpengine)      | Upload + symlink-aware sync of a release to WP Engine over SSH, health check       |
| [deploy-cloudways](actions/deploy-cloudways)    | Upload + symlink-aware sync of a release to Cloudways (key or password SSH auth), health check |
| [remote-plugin-install](actions/remote-plugin-install) | Reconcile third-party plugins/themes against composer.lock with per-package WP-CLI calls over SSH |
| [unmanaged-plugins](actions/unmanaged-plugins) | After a deploy, warn about each plugin on the server that the repository doesn't manage, with what to do about it |
| [safety-net](actions/safety-net)                | Development only: install our Safety Net release as an mu-plugin and fail unless every site reports its data scrubbed — see [above](#safety-net-on-development) |
| [update-readme](actions/update-readme)          | Regenerate the README plugin/theme table from composer.lock                        |
| [check-overrides](actions/check-overrides)      | Probe each npm `overrides` pin and report the ones that are redundant or dangling  |
| [strip-release-markers](actions/strip-release-markers) | Remove release-please marker lines from readme.txt and friends before they ship    |
| [report-deployment](actions/report-deployment) | Record a finished deploy, and the commits it shipped since the environment's last one, in api.linchpin.com's deployment log |
| [rolling-maintenance](actions/rolling-maintenance) | Bring production into the `maintenance` branch, then merge its green Renovate PRs, through the API alone |
| [snapshot](actions/snapshot)                    | Freeze a snapshot of `maintenance` and open its PR, or tidy snapshots, through the API alone |
| [governing-merge](actions/governing-merge)      | Merge Linchpin Governing's green, single-package release and security bumps into production |
| [resolve-merge](actions/resolve-merge)          | Bring one branch into another when GitHub refuses, resolving manifest and lockfile conflicts deterministically — see [below](#resolving-merges) |
| [composer-relock](actions/composer-relock)      | Re-lock a `composer.lock` that no longer agrees with its `composer.json`, moving only the packages Composer names, and push it |
| [adopt-relock](actions/adopt-relock)            | Lock each `sisyphus/adopt/*` branch, where Sisyphus requires a plugin production runs outside the repo, and push it |

## Example Shared Workflow Usage

See [docs/MIGRATION-v3-to-v4.md](docs/MIGRATION-v3-to-v4.md) for complete
caller examples (CI, staging/production deploys, release-please wiring, and
rollback).

```yaml
name: Deploy to Production
on:
  release:
    types: [published]

concurrency:
  group: deploy-production
  cancel-in-progress: false

permissions:
  contents: read
  deployments: write

jobs:
  deploy:
    uses: linchpin/actions/.github/workflows/deploy.yml@v4
    secrets: inherit
    with:
      environment: production
      # Build this release, deploy it, and archive the zip on the release.
      build_for_release: ${{ github.event.release.tag_name }}
```

### Checking npm overrides

Transitive advisories in build tooling get pinned with npm `overrides`, because
the dependents keep declaring a vulnerable range long after a fix ships. Nothing
otherwise tells you the day upstream catches up and a pin stops doing anything,
so they accumulate — and each one is a silent veto on a dependency the rest of
the tree wants to move.

Point it at every project in the repo that has its own lockfile:

```yaml
name: Check npm overrides
on:
  schedule:
    - cron: "0 9 1 * *" # 09:00 UTC on the 1st
  workflow_dispatch:

permissions:
  contents: read

jobs:
  overrides:
    uses: linchpin/actions/.github/workflows/check-overrides.yml@v4
    with:
      # A wp-content-shaped repo usually has several npm projects.
      directories: |
        .
        themes/my-theme
        plugins/my-functionality
        plugins/my-functionality/blocks
      open_issue: true
```

Findings are reported, never enforced: a redundant override may still be wanted
as a security floor, so `fail_on_redundant` is off by default.

To auto-merge non-major Renovate PRs into a monthly `maintenance/YYYY-MM`
branch, add a caller workflow with its own `schedule` trigger (schedules
only fire in the repo where they're defined, so this small wrapper has to
live in the client repo — `auto-merge-maintenance.yml` itself only reacts
to `workflow_call`):

```yaml
name: Auto-merge Maintenance PRs
on:
  schedule:
    - cron: "0 * * * *"
  workflow_dispatch:
    inputs:
      dry_run:
        type: boolean
        default: false

jobs:
  auto-merge:
    uses: linchpin/actions/.github/workflows/auto-merge-maintenance.yml@v4
    secrets: inherit
    with:
      dry_run: ${{ inputs.dry_run || false }}
```

To run the QA platform on deploy — the replacement for the old Ghost
Inspector job — add a job that runs after the deploy. It triggers a run,
polls it to a terminal state, and **fails the deploy when a test is red**
(the `--errorOnFail` behaviour). The only setup a client repo needs is a
per-project bearer token in the `QA_API_TOKEN` secret (minted from the QA
platform):

```yaml
jobs:
  # ... your build + deploy jobs ...

  qa:
    needs: [deploy]
    uses: linchpin/actions/.github/workflows/qa-run.yml@v4
    secrets:
      QA_API_TOKEN: ${{ secrets.QA_API_TOKEN }}
    with:
      project: linchpin-com
      environment: production
      # Optional: narrow to one suite, override the recorded ref, or tune waits.
      # suite: smoke
      # ref: ${{ github.sha }}
      # poll_interval_seconds: 10
      # timeout_minutes: 20
```

## Plugin repositories

mantle and block-alchemy had arrived at the same three workflows independently.
`lint.yml` does not fit a plugin — it is the site shape, with no test suite — so
`php-checks.yml` is the plugin shape instead.

```yaml
jobs:
  php:
    uses: linchpin/actions/.github/workflows/php-checks.yml@v4
    secrets: inherit
    with:
      php_version: '8.2'
      php_extra_version: '8.4'   # second runtime for the suite; empty runs it once
      php_extensions: 'dom, libxml, mbstring'
      setup_command: composer install-wp-core
      composer_scripts: fixer:test
```

Expects `php-lint` and (when PHPCS is on) `check-branch-cs` as composer scripts.
PHPCS runs on pull requests only, since it diffs the base branch. Repo-specific
checks stay in the caller as their own job — mantle's grep for silently-ignored
REST arg keys is not worth parameterising.

```yaml
jobs:
  plugin-check:
    uses: linchpin/actions/.github/workflows/plugin-check.yml@v4
    with:
      build_dir: ./build/mantle
      build_command: |
        npm ci
        npm run build
        bash scripts/build.sh
      exclude_directories: vendor,third-party
      exclude_checks: plugin_updater        # check NAMES
      ignore_codes: plugin_updater_detected # the codes a check emits

  wp-version-checker:
    uses: linchpin/actions/.github/workflows/wp-version-checker.yml@v4
```

`exclude-checks` and `ignore-codes` take different kinds of value and neither
errors on the wrong one — mantle carried codes in `exclude-checks` for a while,
which silently excluded nothing.

`php_version` sets the runner's PHP *and* the wp-env container's, because the
container is what actually activates the plugin. Set it to at least the plugin's
`Requires PHP` header: below that, WordPress refuses to activate and the action
fails with `No plugins activated` having run no checks at all. It defaults to
`vars.PHP_VERSION`, then `8.2`.

Node is resolved to one value: `node_version`, else `.nvmrc`, else `lts/*`, and
setup is skipped entirely without a `package-lock.json` since `cache: npm` fails
outright without one.

In a release, build the zip once and pass it in with `artifact` instead. Plugin
Check then checks the exact file that ships, and skips the checkout, PHP, Node and
build steps:

```yaml
jobs:
  build:
    runs-on: blacksmith-4vcpu-ubuntu-2404
    steps:
      # …checkout, PHP, Node…
      - run: bash scripts/build.sh
      - uses: actions/upload-artifact@v7
        with:
          name: plugin-zip
          path: build/discovery.zip
          compression-level: 0

  plugin-check:
    needs: build
    uses: linchpin/actions/.github/workflows/plugin-check.yml@v4
    with:
      artifact: plugin-zip
      build_dir: ./build/discovery   # last segment is the plugin slug
      php_version: '8.4'             # still sets the wp-env container's PHP

  publish:
    needs: plugin-check
    # …download the same artifact and ship it…
```

The artifact has to hold exactly one zip. The plugin can be wrapped in a
directory named for the slug, or sit at the root of the zip, which are the two
shapes WordPress installs. A wrapping directory that doesn't match
`build_dir`'s last segment is an error. `php_version` still matters, because
wp-env runs the plugin on that PHP. `build_command`, `php_extensions` and
`node_version` go unused.

On a Blacksmith runner, skipping PHP is most of the saving. Blacksmith
registers as self-hosted, so `setup-php` installs PHP through apt there instead
of downloading a prebuilt build, which takes about two minutes a job.

## QA Guard

For client repositories with a `qa/` directory of browser tests managed by the
[QA platform](https://github.com/linchpin/automated-testing).

```yaml
name: QA Guard
on:
  pull_request:

jobs:
  qa-guard:
    uses: linchpin/actions/.github/workflows/qa-guard.yml@v4
    secrets:
      QA_SCHEMA_TOKEN: ${{ secrets.QA_SCHEMA_TOKEN }}
```

Two independent jobs:

- **boundary** — fails when a PR authored by the QA platform's GitHub App changes
  anything outside `qa/`. The platform opens PRs into client production
  repositories, so this is the guardrail on our own tooling. It does not apply to
  PRs authored by people, who legitimately change application code and its tests
  together.
- **schema** — validates every `qa/` file against the Zod schema in
  `linchpin/automated-testing`, and reports targets a test references but
  `targets.yaml` never defines. That last one otherwise fails at run time with
  `Unknown target`, which is a slower and more confusing way to learn about a
  typo.

Set `schema_ref` to pin the schema version if you want the gate to be
reproducible rather than tracking `main`. `qa_path` must match the project's
`qa_path` in the platform, and defaults to `qa`.

## Resolving merges

GitHub's merge API refuses whenever both sides changed neighbouring lines. On a
rolling `maintenance` branch that is nearly always manifests and lockfiles:
Renovate bumps different packages on each side, and the entries sit next to each
other. `resolve-merge` does what a person would, in a checkout of the branch:

```yaml
- uses: useblacksmith/checkout@v1
  with:
    ref: maintenance
    fetch-depth: 0
    filter: blob:none
    token: ${{ secrets.GH_BOT_TOKEN }}

- id: resolve
  uses: linchpin/actions/actions/resolve-merge@v4
  with:
    from: origin/main
    composer-auth: ${{ secrets.PACKAGIST_COMPOSER_AUTH_JSON }}
    npm-token: ${{ secrets.NPM_READ_TOKEN }}

- if: steps.resolve.outputs.resolved != 'true'
  run: echo "Left for a person: ${{ steps.resolve.outputs.reason }}"
```

| Conflicted file | Resolved by |
| --- | --- |
| `package.json`, `composer.json` | A three-way merge by key, each value from the side that changed it. When both raised the same dependency, or the release `version`, the higher one wins |
| `package-lock.json` | A three-way merge by package entry, then `npm install --package-lock-only` repairs it against the merged `package.json` and `npm ls` checks the tree |
| `composer.lock` | Keeping this side's lock and re-applying each package the other side moved, at the version it locked. A package one side removed stays removed when the merged `composer.json` no longer asks for it, and a constraint neither lock satisfies is re-locked by [composer-relock](actions/composer-relock) |

It gives up, pushes nothing and says why (`resolved` is `false`, `reason` and
`unresolved` say what is left) when:

- any other file conflicts;
- both sides changed some other key to different values;
- npm moves a package already in the tree that neither side moved;
- both sides moved the same Composer package, and the merged `composer.json`
  still asks for it.

npm's own lockfile conflict handling is not used: it re-resolves freely, and on
linchpin.com's #1890 it moved 74 untouched packages, one of them a major.

### Handing a conflict to Sisyphus

Any other conflicted file can go to Sisyphus, which asks ai.linchpin.com for an
answer (LINCHPIN-5903). Sisyphus does the asking, so no runner waits on a model.
The two hand over on branches named for the exact pair of commits, so an answer
for an older pair never applies:

| Branch | Written by | Holds |
| --- | --- | --- |
| `sisyphus/conflicts/<this side's commit>-<the other's>` | this action, with `publish-conflicts: true`, when it gives up | each conflicted file with diff3 markers, so every hunk carries its base, and `.sisyphus/conflicts.json` |
| `sisyphus/resolutions/<the same pair>` | Sisyphus | its answer for each file, and `.sisyphus/resolutions.json` saying which model resolved what |

When the resolutions branch exists for the pair being merged, each conflicted
file takes its answer instead of giving up. An answer that still has conflict
markers, or fails `php -l` or a JSON parse, is refused. The merge commit names
every file resolved this way for review, the `model-resolved` output lists them,
and a merge that succeeds deletes both branches.

npm and Composer run with scripts and plugins off, since the job holds a token
that can push. `resolve-merge.sh` runs locally too: `MERGE_FROM=origin/main
DRY_RUN=true bash actions/resolve-merge/resolve-merge.sh` resolves and commits
in your checkout and pushes nothing.

## Rolling maintenance

One permanent `maintenance` branch, never closed and never dated. Renovate
raises non-majors against it; the rolling job brings production in and merges
what is green; Sisyphus on packagist.linchpin.com copies production's data to dev
each night, deploys `maintenance` there and tests it; and a passing night becomes
a snapshot PR that a person merges. Nothing reaches production without that
merge and a published release.

A site repo needs three thin callers, which Sisyphus dispatches by file name.
[templates/rolling-maintenance](templates/rolling-maintenance) has them:

| Caller | Calls | Sisyphus dispatches it to |
| --- | --- | --- |
| `maintenance.yml` | `rolling-maintenance.yml` | bring production in and merge updates before each nightly deploy |
| `deploy-dev.yml` | `deploy.yml` with `environment: development` and `safety_net: true` | deploy `maintenance` to dev |
| `snapshots.yml` | `snapshots.yml` | freeze the night's commit into the promotion target, or refresh a promotion's branch from the branch it goes into |

The callers keep the triggers and the run name, because a dispatch returns no
run id: Sisyphus finds its run by the `correlation_id` it puts in the name.
They also give a dispatch its own concurrency group. GitHub keeps one pending
run per group, so in a single group a push or a finished CI run can replace the
dispatch Sisyphus is waiting for, and the night fails as cancelled.

```yaml
jobs:
  roll:
    uses: linchpin/actions/.github/workflows/rolling-maintenance.yml@v4
    secrets: inherit
    with:
      dry_run: ${{ inputs.dry_run || false }}
      # Only where they differ from the defaults:
      # branch: maintenance
      # production_branch: ''          # the default branch
      # skip_checks: npm audit         # required on production, never run into maintenance
      # governing_commit_prefix: 'build(composer):'
```

- **The branch is `maintenance`.** Git cannot hold it beside `maintenance/YYYY-MM`
  branches, so close the monthly window, and delete the old `maintenance.yml`
  caller of the monthly workflow, first; the job refuses to create the branch
  while one exists.
- **Required checks come from production's ruleset**, read at run time. A check
  that only runs on PRs into production (linchpin.com's `npm audit`) goes in
  `skip_checks`, or no update into `maintenance` ever turns green.
- **A conflict goes to resolve-merge, then Sisyphus, then a person.** Manifests
  and lockfiles are resolved deterministically; any other conflicted file is
  published for Sisyphus to answer; only when both give up does one
  `maintenance-conflict` issue open. Sisyphus reads that label.
- **No checkout, no repository code.** The scripts ship with the actions, so
  nothing from the site repository, nor from a PR `workflow_run` fires for, runs
  with `GH_BOT_TOKEN`. A checkout happens only to resolve a refused merge.
- **Snapshot targets are any branch** other than `maintenance`: production, or a
  staging branch that promotes to it. The caller's `target` choice lists the
  ones the site uses.
- **`mode: refresh` brings `base` into `head`** when a promotion's PR has fallen
  behind and GitHub's update-branch refuses: typically staging's PR into
  production after a release moved composer.json's `version` and composer.lock's
  content-hash. It checks the two through the API first (a `head` that already
  has every commit of `base` is done without a checkout), then runs
  resolve-merge and pushes `head` with `GH_BOT_TOKEN`, so the push deploys `head`
  like any other. It never pushes to the production branch, and it fails, with
  the files in the summary, when resolve-merge gives up. `publish_conflicts`
  hands any other file to Sisyphus, and a later refresh applies its answers.
  Sisyphus dispatches it with `mode`, `head`, `base` and `correlation_id`; a
  caller from before refresh is updated by running `bin/convert-repo` again.
- Every script runs locally with `DRY_RUN=true`, for example
  `GH_REPO=linchpin/example-site DRY_RUN=true actions/rolling-maintenance/rolling-maintenance.sh`.

### Converting a site repository

`bin/convert-repo` moves one site repository onto rolling maintenance, from a
checkout of this repository with `gh` logged in as a repository admin. Without
`--apply` it only reports; run it again at any time, and it makes only the
changes still missing:

```bash
bin/convert-repo linchpin/example-site --dev-site-id 123456 --promotion-target staging
bin/convert-repo linchpin/example-site --dev-site-id 123456 --promotion-target staging --close-windows --apply
```

It closes monthly windows that hold only Renovate's commits (`--close-windows`;
one with a person's commits is left for a person), creates `maintenance`, opens
one PR with the three callers, the Renovate `rolling-maintenance` preset and the
window's workflows removed, sets up dev's GitHub environment (the one already
deploying to dev's site id, else `development`) to deploy `maintenance` only,
and adds the "Green checks into maintenance" ruleset from production's required
checks. A line starting `!` needs a person, and the exit status is then 2.
`--out <dir>` writes the files the PR would change, to read them first.

### Onboarding a site

`bin/onboard-site` is the whole onboarding, with `bin/convert-repo` as its
step 4. It asks for the client, its production site, dev and staging (from the
client's Pressable staging sites, flagging any another site already uses),
then the repository and where snapshots go. It reads Safety Net's status route
on dev over HTTPS, as Sisyphus's preflight does every night, and stops when it
cannot: no DNS record, no certificate yet, Cloudflare Access or a password in
front of dev, or a redirect elsewhere. It picks the next free run time,
converts the repository, and enrolls the site in Sisyphus, paused. Once the
conversion PR is merged it runs the first Deploy to Dev, so Safety Net is on dev
before any night. Once that passes, it enables the site and starts one Run now.

```bash
export SISYPHUS_AUTH='your-username:application password'   # packagist.linchpin.com › Users › Profile
bin/onboard-site                                  # the plan, picking from lists
bin/onboard-site www.example.com --close-windows --task LINCHPIN-1234 --apply
```

It stops at the first step that needs a person and says what to do. Run it
again afterwards: the picks are read back from the enrollment, and finished
steps are skipped. Every pick has a flag (`--dev`, `--staging`, `--repo`,
`--promote`, `--run-time`) for running it without a terminal. Three things stay
with a person: creating dev on Pressable when the client has none, its DNS
records, and mapping a Ghost Inspector suite to dev in Sisyphus.

## The monthly maintenance window

Three workflows make up the maintenance model, and they only work together:

| Workflow | Does |
| --- | --- |
| `maintenance.yml` | **Opens** `maintenance/YYYY-MM` and the draft PR |
| `auto-approve-maintenance.yml` | Approves Renovate PRs stacked onto it |
| `auto-merge-maintenance.yml` | Merges the approved ones |

Only the last two were shared. The first was copied into 43 repositories, and
42 of those copies push a bare branch and open no PR — so auto-approve has
nothing to approve.

```yaml
name: Monthly Maintenance Branch
on:
  schedule:
    - cron: '0 0 1 * *'  # 00:00 on the first of the month
  workflow_dispatch:
    inputs:
      dry_run:
        description: "Report what would be created and write nothing"
        type: boolean
        default: false

jobs:
  open-window:
    uses: linchpin/actions/.github/workflows/maintenance.yml@v4
    with:
      dry_run: ${{ inputs.dry_run || false }}
    secrets:
      GH_BOT_TOKEN: ${{ secrets.GH_BOT_TOKEN }}
```

- `base` defaults to the repository's own default branch. Don't hardcode `main`
  — eight of these repositories use `master`.
- `label` defaults to `maintenance` and is created if missing; `gh pr create
  --label` fails outright without it.
- Idempotent, so a `workflow_dispatch` re-run after a partial failure is safe.
- `GH_BOT_TOKEN` must not be swapped for `GITHUB_TOKEN` — a PR it authors
  triggers no required checks.
- The branch name shape is **not** an input: `auto-merge-maintenance.yml` guards
  on `^maintenance/[0-9]{4}-[0-9]{2}$`.
- The PR opens as `chore(NO-TASK): Merge the YYYY-MM maintenance window`, a
  conventional commit, so PR-title and commitlint checks accept it. Retitle it
  with the maintenance task's key before merging if the repo tracks one.
- **An older window still open is flagged, never closed.** Its PR gets the
  `overdue_label` (default `maintenance-overdue`, created if missing) and one
  comment; an empty `overdue_label` skips this. Renovate raises each update
  against every open window, so an overdue one collects duplicates, but it can
  also hold work or security fixes the base branch lacks. Older window branches
  with no PR are listed in the run summary. `dry_run` reports both.
- **Merge the window with a merge commit or a rebase merge, never a squash.**
  Each Renovate group lands on the window as its own conventional commit; a
  squash collapses the month into one commit that release-please cannot read,
  and a bad group can no longer be reverted alone. The `maintenance-window`
  skill in [linchpin/skills](https://github.com/linchpin/skills) owns the full
  procedure.
- Pair it with the Renovate add-on preset
  `github>linchpin/renovatebot-config:maintenance-window` to keep majors out of
  the window: each then gets its own PR against the default branch.

## Renovate Bot Scanning Configurations

| File                             | description                                               |
| -------------------------------- | --------------------------------------------------------- |
| [global.json](global.json)       | Shared global config for renovatebot                      |
| [wordpress.json](wordpress.json) | Shared config for renovatebot for WordPress installs.     |
| [js.json](js.json)               | Shared config for javascript projects (gulp builds, etc ) |

## README.md Updates

When your local project uses [Release Please](https://github.com/googleapis/release-please-action) that action will handle bumping the version numbers of all files you define within the release-please-config.json. However it doesn't take into account replacing arbitrary strings such as release date or updating the list of plugins updated within this release. The [update-readme.yml](.github/workflows/update-readme.yml) workflow seeks to fix that by updating the readme.md of your project with relevant information.

### Current Tags

| Tag                                                                            | Description                                                                                       |
| ------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------- |
| `<!-- x-linchpin-plugin-list-start -->.*<!-- x-linchpin-plugin-list-end -->`   | Update a table of the plugins that are currently installed within the projects composer.lock file |
| `<!-- x-linchpin-release-date-start -->.*<!-- x-linchpin-release-date-end -->` | Update the release date of your project                                                           |

## More Useful Configs

| File                                     | Description                                                                                                       |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| [default.distignore](default.distignore) | Default .distignore applied during the release build if no .distignore is provided within your project (a copy is bundled in [actions/build-release](actions/build-release)) |

![Linchpin](https://raw.githubusercontent.com/linchpin/brand-assets/master/github-banner@2x.jpg)
