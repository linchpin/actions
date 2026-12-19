---
title: Security overrides
access: internal
---

How Linchpin fixes an advisory in a transitive npm package, why an `overrides` entry is a security floor and not a dependency, and how one comes out. This page is internal: it records the evidence behind the December 2026 change, drawn from Linchpin's own and client repositories. The rules themselves live in the [`security-updates` skill](https://github.com/linchpin/skills/blob/main/skills/security-updates/SKILL.md) and the *Security fixes* section of the [Renovate preset README](https://github.com/linchpin/renovatebot-config#security-fixes); see also [Renovate presets](../renovate-presets.md).

## The short version

| Question | Answer |
| --- | --- |
| A package nothing in `package.json` names is vulnerable | Add an `overrides` entry with the vulnerable range in its key, one per affected major: `"ws@>=8.0.0 <8.17.1": "^8.17.1"` |
| Does Renovate keep the override current? | No. The shared preset disables every override, so only an advisory moves one |
| When does it come out? | When no parent's declared range overlaps the key. npm stops applying it that day, so removing it is cleanup |
| Who merges a security fix? | A person. Renovate raises it on the default branch and on `maintenance`, and never automerges it |

## How a range-keyed override works

An override key may carry a version range. npm applies the entry only to a dependency whose **declared** range overlaps the key: `@npmcli/arborist` checks `semver.intersects` between the parent's spec and the key, not the version that happens to be installed.

```json
"overrides": {
	"ws@>=7.0.0 <7.5.10": "^7.5.10",
	"ws@>=8.0.0 <8.17.1": "^8.17.1"
}
```

- **It moves only vulnerable copies.** A parent that asks for `ws ^8.18.0` never overlaps `>=8.0.0 <8.17.1`, so its copy is left alone. An unkeyed `"ws": "^8.17.1"` would rewrite every copy, and drag a parent on `ws ^7` onto 8.x.
- **It covers every parent.** linchpin.com carried `ws` under six parents, one nested entry each. Two keyed entries cover all of them, and cover a seventh parent added next month without anyone noticing it arrived.
- **It retires itself.** Once no parent's declared range overlaps the key, npm stops applying it.
- **It records the advisory.** The key is the vulnerable range; the value is the first patched version.
- **Renovate ignores it.** The key is not a valid package name, so Renovate skips the entry (`skipReason: invalid-name`).

Give each affected major its own key with its own patched version. A single `"ws@<8.17.1"` overlaps `ws ^7.3.1` as well, and forces those copies onto 8.x. Nest an entry under a parent only when that parent needs something the others don't, usually a jump across a major because its own major has no patched release: `"sockjs": { "uuid@<11.1.1": "^11.1.1" }`.

Checked on npm 11.20 in December 2026:

| Override | Parent declares | Result |
| --- | --- | --- |
| `"uuid@<9.0.0": "^9.0.1"` | `sockjs`: `uuid ^8.3.2` | Applied: 9.0.1 |
| `"uuid@<8.0.0": "^9.0.1"` | `sockjs`: `uuid ^8.3.2` | Inert: 8.3.2 stays |
| `"uuid@>=3.0.0 <3.4.0": "^3.4.0"` and `"uuid@>=8.0.0 <9.0.0": "^9.0.1"` | `request`: `uuid ^3.3.2`, `sockjs`: `uuid ^8.3.2` | Each moves only its own line: 3.4.0 and 9.0.1 |

## What Renovate does

The [shared preset](https://github.com/linchpin/renovatebot-config) sets this up for every repository that extends it:

- **No routine update for an override.** `matchDepTypes: ["overrides"]` with `enabled: false`.
- **Security fixes still arrive.** `vulnerabilityAlerts.enabled: true` lets a `[SECURITY]` fix past any `enabled: false` rule, because Renovate merges an alert's rule with `force`, after every other rule. Renovate's own `security:only-security-updates` preset uses the same pattern.
- **On every base branch, never automerged.** A fix is raised on the default branch as well as `maintenance` or the monthly window, and `automerge: false` means a person merges it. In a rolling repository, the `maintenance` copy closes itself once the default branch's fix comes in.
- **Range-keyed entries are skipped outright**, so they get no security PR either. A new advisory produces a new Dependabot alert, and a person adds a key for it.

Renovate reads an *unkeyed* override's installed version from the top-level lock entry only. With two majors installed, it credits the top-level copy to the entry on the other major. In a dry run on a client site, a `ws` advisory fixed in 8.23.4 rewrote `"webpack-bundle-analyzer": { "ws": "^7.5.14" }` to `^8.23.4`, a major its parent does not accept. Range-keyed entries avoid this, because Renovate never reads them.

## Why it changed

Until December 2026 the preset had Renovate keep every override current. Consuming repositories set `rangeStrategy: bump`, so each patch release of a transitive package rewrote its override, in a PR of its own.

| Finding | Where |
| --- | --- |
| 118 PRs labelled `overrides` from 2026-10-18 to 2026-12-19, and 4 were `[SECURITY]` fixes | Seven repositories; linchpin.com alone had 57 |
| Six `allowedVersions` holds, each written after Renovate forced a major onto an override | linchpin.com `renovate.json` (#2040, #2041, #2130, #2131, #2313, #2314) |
| `body-parser` 2 merged onto express 4 by mistake, then reverted | linchpin-blocks, LB-213 |
| Routine override bumps labelled `automerge-safe` and merged unreviewed, including `katex ^0.18.2 → ^0.19.1` | A client site on rolling maintenance, through `rolling-maintenance.json` |
| 30-, 40- and 4-advisory fixes written by hand, one nested entry per parent | linchpin.com #2036, #2311, #2548 |

Renovate dry runs before and after the change:

| Repository | Override updates before | After | After, with a `ws` advisory injected |
| --- | --- | --- | --- |
| A client site | 45 of 49 updates, 9 of them `cross-spawn` majors | 0 | 12 `[SECURITY]` bumps on unkeyed entries; 0 once keyed |
| linchpin.com | 78 of 164 updates | 0 | — |

## How others handle it

- **Renovate** only updates what a manifest declares. Its OSV alerts cover direct dependencies only, and it has no transitive remediation for npm. An override is the only way to reach a transitive package, and Renovate offers no way to retire one.
- **pnpm** writes this exact form. `pnpm audit --fix` adds overrides keyed on the vulnerable range by default, such as `"lodash@<2.1.0": "^2.1.0"`. pnpm 11 added `--fix=update` for teams that want a lock file update instead.
- **Dependabot** only updates the lock file, or bumps the parent when it must. It never writes an override.
- **Retirement is handled by separate tools, not the update bot.** OWASP cve-lite-cli's OA009 rule flags a *stale floor*, an override whose floor every parent's declaration already meets, which is our test, and removes it automatically. OpenRewrite has a recipe that removes overrides the tree already satisfies, like our [`check-overrides`](dependency-checks.md). Pastoralist records why each override exists and removes unused ones.
- **Composer 2.9** turned on `audit.block-insecure` by default. `composer update` and `composer require` refuse versions with a known advisory, which makes most per-advisory `conflict` floors unnecessary. Reportedly it does not apply to `composer install` from a lock file, so `composer audit` in CI still matters. Our `conflict` recipe is unchanged for now.

## Retiring an entry

An entry comes out when no parent's own declared range admits the vulnerable version any more, or when the parent has left the tree.

- **Range-keyed:** `npm explain <pkg>` lists every parent's declared range. Once none of them overlaps the key, the entry is inert and can go. Once [linchpin.com#2601](https://github.com/linchpin/linchpin.com/pull/2601) merges, linchpin.com's daily [override audit](https://github.com/linchpin/linchpin.com/blob/main/tools/ci/override-audit.mjs) reports such an entry as CANDIDATE.
- **Unkeyed:** `npm view <parent>@<installed version> dependencies.<pkg>`. The `check-overrides` workflow's *redundant* only means the tree would resolve high without the entry today, which is not the removal test.

Delete the entry, reinstall, and run `npm ci`, `npm ls <pkg>` and `npm audit`. A clean audit with the entry gone is the proof.

## Rollout

| Change | Pull request |
| --- | --- |
| Preset: overrides disabled, security fixes on every base branch and never automerged | [renovatebot-config#26](https://github.com/linchpin/renovatebot-config/pull/26) |
| Standard: `security-updates` 2.0.0 | [skills#93](https://github.com/linchpin/skills/pull/93) |
| linchpin.com: 116 entries keyed, six holds removed, audit and lint taught the form | [linchpin.com#2601](https://github.com/linchpin/linchpin.com/pull/2601) |
| A client site on rolling maintenance: 39 entries keyed, against `maintenance` | In the client repository, linked from the ClickUp task |

Other repositories key their overrides the next time someone touches them. Keying an entry in place (`"sockjs": { "uuid": "^11.1.1" }` → `"sockjs": { "uuid@<11.1.1": "^11.1.1" }`) applies to exactly the same edges while the parent still admits a lower version. In both converted repositories every root resolved the same tree, with byte-identical lock output.

Open follow-ups: teach `check-overrides` to report range-keyed entries no parent overlaps and open the removal PR, and decide whether Composer 2.9's blocking replaces our `conflict` floors.

## Sources

- npm: `getEdgeRule` in [`@npmcli/arborist` `override-set.js`](https://github.com/npm/cli/blob/latest/workspaces/arborist/lib/override-set.js)
- Renovate: [`vulnerabilityAlerts`](https://docs.renovatebot.com/configuration-options/#vulnerabilityalerts), [`osvVulnerabilityAlerts`](https://docs.renovatebot.com/configuration-options/#osvvulnerabilityalerts), [overrides extraction](https://github.com/renovatebot/renovate/blob/main/lib/modules/manager/npm/extract/common/overrides.ts)
- [pnpm audit](https://pnpm.io/cli/audit)
- [OWASP cve-lite-cli: override hygiene](https://owasp.org/cve-lite-cli/docs/override-hygiene) and [OA009](https://owasp.org/cve-lite-cli/docs/override-hygiene/oa009)
- [OpenRewrite: remove redundant overrides](https://docs.openrewrite.org/recipes/node/security/remove-redundant-overrides)
- [Pastoralist](https://www.npmjs.com/package/pastoralist)
- [Composer 2.9 release](https://blog.packagist.com/composer-2-9/)
