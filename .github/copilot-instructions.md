# CubeCloud Skills Bundle — Copilot instructions

## What this repo is

A Windows PowerShell toolkit where **the scripts are the product** — there is no application
code. Running the installer provisions a global VS Code Copilot Chat stack **onto the machine,
outside this repo**: skills into `~/.agents/skills/` (mirrored to `~/.claude/skills/`), CLIs onto
`PATH`, MCP servers into VS Code `User/mcp.json`, fork mirrors into `~/dev/forks/JZKK720/`, and
governance docs/scan logs into `~/.agents/` and `~/dev/upstream/`. Editing code here means editing
the installer, the skill manifest, the verification scripts, or the vendored skill sources.

Headline shape (v1.9.24): the manifest has **311 rows** (**309 active + 2 disabled**), and a
provisioned reference machine has **339 skill directories on disk** (309 installed active rows +
3 unmanaged skills declared in
[../setup/skills-unmanaged.txt](../setup/skills-unmanaged.txt) (2 CLI-owned helpers `100x`/`unslop-text` + 1 hand-port `gstack-review`) + 27 extension-provided skills),
**23 CLIs**, **12 MCP servers**,
**66 fork mirrors provisioned** (66 present on this machine), **74 DESIGN.md files**,
**59 `local/*` manifest rows** across **62 vendored directories** under
[../upstream/](../upstream/), and **39 reviewed suppression baselines** under
[../baselines/](../baselines/).

**[../README.md](../README.md) is the single source of truth for published counts**;
[../setup/skills-list.csv](../setup/skills-list.csv) is the real source of truth for the skill
manifest. CI enforces a subset of the claims (see below). When counts disagree, measure the live
manifest first, then fix the docs rather than letting prose drift. Note that a bare repo checkout
has no `~/.agents/skills`, `~/.claude/skills`, `~/dev/...`, or live `mcp.json`; repo-artifact checks
still pass, while installed-machine audits report missing state until provisioning is run.

## The one rule that bites: counts must reconcile, and CI enforces it

The row count of [../setup/skills-list.csv](../setup/skills-list.csv) — rows matching
`^[a-zA-Z][^|#]*\|`, not comment/blank lines — is the real source of truth.
[../bin/check-bundle-integrity.ps1](../bin/check-bundle-integrity.ps1) (run by the
[bundle-integrity](workflows/bundle-integrity.yml) workflow on every push/PR as `pwsh`) **fails CI**
unless all of these reconcile:

- every `.ps1` under `bin/`, `setup/`, and the repo root parses (PowerShell AST check);
- [../setup/mcp.json.template](../setup/mcp.json.template) and `.vscode/tasks.json` are valid JSON;
- manifest rows are well-formed, names are unique, and every `local/*` row resolves to a
  `SKILL.md` under `upstream/<name>` or its optional 5th-column path;
- the README `skills-N%20bundled` badge, `N bundled skills (` and `Skills (N bundled` claims,
  `manifest of N entries` layout line, active/disabled split, and
  [../setup/SETUP_GUIDE.md](../setup/SETUP_GUIDE.md)'s `N manifest entries` claim all equal the
  manifest-derived values;
- the `N bundle skills` claim in [../AGENTS.md](../AGENTS.md) equals the manifest;
- every count-stamping regex in [../bin/make-release.ps1](../bin/make-release.ps1) still exists
  and matches README at least once (a zero-match regex silently leaves stale numbers behind);
- every backticked CLI name in the README's CLIs row appears in
  [../bin/verify-state.ps1](../bin/verify-state.ps1), and the README MCP count equals the server
  count in `setup/mcp.json.template`;
- on a provisioned machine only: every directory in `~/.agents/skills/` is a manifest row, a
  VS Code extension skill, or a declared row in
  [../setup/skills-unmanaged.txt](../setup/skills-unmanaged.txt); that allowlist has no duplicate
  or stale rows; and the README per-disposition breakdown matches
  [../setup/skills-unmanaged.txt](../setup/skills-unmanaged.txt). This section prints `SKIP` on a
  bare repo checkout.

So if you **add or remove a manifest row, update README and the AGENTS.md/SETUP_GUIDE counts (plus
`verify-state.ps1` for a new CLI, or `mcp.json.template` for a new server) in the same change**, or
CI goes red. The integrity gate inspects repo artifacts (no installed skills/CLIs/MCP required), so
it is the first thing to run after touching the manifest, docs, templates, or any `.ps1`.

## Verify / lint / "test" commands

There is no unit-test framework; verification is script-driven. Pick the **narrowest** script for
what you changed — that is the "single test" equivalent.

| Scope | Command | Notes |
| --- | --- | --- |
| Repo artifacts only (what CI runs) | `pwsh -NoProfile -File bin/check-bundle-integrity.ps1` | AST-parses every `.ps1` in `bin/` + `setup/`, validates `mcp.json.template` + `.vscode/tasks.json` JSON, checks CSV integrity + `local/*` resolution, reconciles all counts, and checks CLI/MCP claims. Exit 1 on any FAIL; WARN never fails. **No install needed.** |
| Installed machine, full | `.\bin\full-audit.ps1` | Canonical parameter-less audit; **8** inline phases: MCP config + daemon liveness probes → 10 CLI version probes → `skills-ref validate` per skill → SKILL.md frontmatter check → `~/.claude/skills` mirror parity → disabled/docs/forks existence → SkillSpector sample re-scan → SkillEvaluator advisory quality + Tier 2 duplicate detection. Writes `~/dev/upstream/AUDIT_REPORT.md`; final line `PASS: N | FAIL: N | WARN: N | ADVISORY: N` (report WARN and ADVISORY separately, never unioned). |
| Installed machine, fast | `.\bin\fast-audit.ps1` | Same result matrix minus the hanging MCP-daemon probes. |
| Quick global-state check | `.\bin\verify-state.ps1` | Console-only PASS/MISS/FAIL/INFO, exit 1 on failure; checks **21 CLIs**, the `rea` Node floor (22.x>=22.23.4 / 24.x>=24.22.1 / 26.12.1+), SkillOpt server file, parked-skill discoverability, and reads the expected MCP set from `setup/mcp.json.template`. |
| MCP servers in isolation | `.\bin\mcp-smoke-test.ps1` | Per-server deterministic probes; `markitdown`, `loop-engineering`, `rea` use a real JSON-RPC handshake via `mcp-handshake-probe.py`, `skillopt` uses `skillopt-mcp-probe.py`, other servers use bounded probes. Writes `~/dev/upstream/MCP_SMOKE_TEST.md`. |
| One skill / targeted check | `.\bin\repair-skill-frontmatter.ps1 -Path ~/.agents/skills/<name>` | Repairs/normalizes one skill (or a collection) via `skills-ref validate`; use `skills-ref validate <dir>` directly for read-only validation. For the security gate, run `skillspector scan <dir> --no-llm --baseline baselines/<name>.baseline.yaml` (use the resolver order below). |
| One MCP config file | `.\bin\validate-mcp.ps1 [-McpPath <path>]` | Validates JSON and asserts every server in `mcp.json.template` is configured; exits non-zero on a missing bundle server. |
| Advisory / suppression probes | `.\bin\check-advisories.ps1 [skill ...]` or `.\bin\skillevaluator-advisory.ps1 -Path <skill-dir>` | Advisory only; `skillspector` remains the sole blocking gate. |
| Inside VS Code | Run the `verify-global-bundle` task | → [../bin/verify-global-bundle.ps1](../bin/verify-global-bundle.ps1); avoids large inline `-Command` quoting failures. Delegates MCP checks to [../bin/validate-mcp.ps1](../bin/validate-mcp.ps1). Workspace tasks also expose `full-audit`, `fast-audit`, `mcp-smoke-test`, and `verify-all` in [../.vscode/tasks.json](../.vscode/tasks.json). |

Install / maintenance entry points (run from the **repo root**):

- Install everything: `powershell -NoProfile -ExecutionPolicy Bypass -File .\setup\setup-global-skills.ps1`
  — switches: `-SkipForks`, `-SkipAudit`, `-IncludeAdditionalEditorProfiles`, `-IncludeArchifyCli`.
- Add one skill: `.\setup\install-skill.ps1 -Repo owner/repo -Name skill-name` (`-Disabled`,
  `-SkillRelPath ...`, `-SourcePath ...`, `-BaselinePath ...`). `setup\install-skill.ps1` is the
  canonical helper and is deployed to `~/dev/bin/install-skill.ps1`; `bin/install-skill.ps1` is an
  older divergent copy missing `Repair-SkillFrontmatter` — do not edit it as the source of truth
  without first reconciling the two.
- Sync fork mirrors: `.\bin\sync-fork-upstreams.ps1 [-DryRun]` (shallow fetch + ff/reset; see
  maintenance notes below).
- Missing/refresh skills: `.\bin\install-missing-skills.ps1 [-Refresh]` (see `-WhatIf` and
  whole-tree caveats below).
- Safe update pass: `.\bin\safe-update-pass.ps1` (uv tools + pinned `scrapling`/`headroom` repairs
  + gbrain + MCP smoke). Cut a release: `.\bin\make-release.ps1 -Version ... -BundledCount ...
  -OnDiskCount ... [-DryRun] [-NoPush]` (requires clean `main`, updates CHANGELOG/README/tag/release).

## Upstream evaluation notes

When asked to update all bundle skills/tools/kit with their upstreams, or to evaluate adding new
repositories to `origin/main`:

- **Refresh order:** fetch `origin` and inspect the repo's current state; run
  `bin/sync-fork-upstreams.ps1` (then check the summary for `Failed`/skips); review/refresh
  installed skills with `bin/install-missing-skills.ps1 -Refresh` or explicit `setup\install-skill.ps1`;
  re-run `bin/safe-update-pass.ps1`; then verify with the narrowest gates and, on a provisioned
  machine, `full-audit` / `mcp-smoke-test`.
- **New repo adoption is a gate + counter change, not just a manifest line:** inspect the upstream
  for `SKILL.md` and required runtime, scan the exact payload with
  `skillspector scan --no-llm`, decide clean install vs reviewed baseline vs comment-parked
  (with reason code), then update manifest/README/AGENTS/SETUP_GUIDE/installer/fork maps and run
  `check-bundle-integrity.ps1`.
- **The 2026-12-15 evaluation adopted 27 active skills from the eight requested repos**
  ([../docs/plans/2026-12-15-upstream-skill-adoption-eval.md](../docs/plans/2026-12-15-upstream-skill-adoption-eval.md)):
  `rust-anything` (1), `leanrea` (1), `icm-architect` (1), `100x-engineer-skill`
  (12 `100x-*` mode skills + `prove-it`), `TokenEconomizer` (5 command skills), and 6 new
  `ibelick/skills` UI skills. `ui-skills` rows now point at `ibelick/skills` (the old
  `ibelick/ui-skills` repo is the website/registry). Gate-parked: root `100x` (CRITICAL),
  `extract-taste` (HIGH), `session-reels` (CRITICAL). Skipped: `anomalyco/rune` and
  `baidu/Unlimited-SVG` (no `SKILL.md`). The 2026-11-19 evaluation is in
  [../docs/plans/2026-11-19-upstream-skill-adoption-eval.md](../docs/plans/2026-11-19-upstream-skill-adoption-eval.md);
  the duplicate review is in
  [../docs/plans/2026-11-20-skill-duplicates.md](../docs/plans/2026-11-20-skill-duplicates.md).
- **Local-state caveat:** this checkout is provisioned on this machine (`~/.agents/skills` = 313 on disk here: 309 active + 2 CLI-owned + 1 hand-port + 1 extension; reference machine 339
  non-dot dirs with 27 extension skills (309 active + 2 CLI-owned + 1 hand-port + 27 extension)), `~/.claude/skills` = 314,
  66 fork mirrors, live `mcp.json` with 12 servers). Re-run
  `full-audit` / `verify-state` / `mcp-smoke-test` after any change; do not claim an
  installed-machine audit passed from stale output.
- **Documentation truth:** README is the published counter source, the manifest is the raw truth,
  and `DEPRECATIONS.md` / `CHANGELOG.md` / `docs/plans/` are the audit trail for decisions. Link
  and cite them rather than duplicating their history in code comments.

## Architecture: two worlds

**1. Repo artifacts (what you edit):**

- [../setup/](../setup/) — the installer and its config: `setup-global-skills.ps1` (phases 0–7),
  `install-skill.ps1` (the security-gated scan→validate→copy helper), `skills-list.csv` (the
  manifest), `mcp.json.template` (the 12-server source of truth), `skills-unmanaged.txt`.
- [../bin/](../bin/) — audit / verify / repair / release scripts. All share the prelude in
  [../bin/lib/bundle-common.ps1](../bin/lib/bundle-common.ps1) (dot-source it; see conventions).
- [../upstream/](../upstream/) — vendored skill sources for `local/*` manifest rows (clean ports of
  SkillSpector-blocked upstreams) plus governance docs and generated audit reports.
- [../baselines/](../baselines/) — SkillSpector suppression baselines (`<name>.baseline.yaml`).
- [../plans/](../plans/), [../docs/plans/](../docs/plans/) — dated, step-by-step plan/eval reports.

**2. Install targets (what the installer writes, outside the repo):** `~/.agents/skills/` (+
`~/.claude/skills/` mirror), CLIs on `PATH`, VS Code `User/mcp.json`, `~/dev/forks/JZKK720/`,
`~/dev/upstream/*.md` reports. Audit scripts inspect **these**, so they only pass on a provisioned
machine; `check-bundle-integrity.ps1` inspects only the repo and passes anywhere.

Data flow: `setup-global-skills.ps1` Phase 4 reads each `skills-list.csv` row and shells out to
`install-skill.ps1`, which runs `skillspector scan --no-llm --baseline <...>` (exit 0 = install,
1 = hard block, 2 = error) then `skills-ref validate` (advisory) before copying the skill into
both skill roots. [../Update-Skills.ps1](../Update-Skills.ps1) is a thin legacy CSV-driven wrapper
over the same helper.

## Key conventions (non-obvious)

- **Manifest format** — `skills-list.csv` is **pipe-delimited**, not comma:
  `repo|name|skillRelPath|disabled[|localSourcePath]`. Lines starting with `#` are parked skills
  (kept with an inline reason code), not active rows. A row is "active" per the regex
  `^[a-zA-Z][^|#]*\|`; the 4th field `true` means disabled.
- **`local/*` rows install from disk, never GitHub** — a row whose repo field is `local/<name>`
  is a hand-authored port vendored at `upstream/<name>/` (or the optional 5th-column path). The
  installer resolves it to `-SourcePath` and **skips** it if `SKILL.md` is missing; the integrity
  gate fails if any `local/*` row has no `SKILL.md`. Never rewrite a `local/*` row into a clone URL.
- **Adding a new skill/repo** — add the manifest row (`owner/repo|name|skillRelPath|disabled`),
  update README + AGENTS.md + SETUP_GUIDE counts in the same change, add a baseline only after
  reviewing scanner findings, and if the repo is fork-mirrored add it to both the clone lists in
  [../setup/setup-global-skills.ps1](../setup/setup-global-skills.ps1) and the `$upstreamMap` in
  [../bin/sync-fork-upstreams.ps1](../bin/sync-fork-upstreams.ps1). Gate the skill through
  `setup\install-skill.ps1`; never bypass SkillSpector on a new install.
- **Shared prelude** — dot-source [../bin/lib/bundle-common.ps1](../bin/lib/bundle-common.ps1) in
  new `bin/` scripts: `Initialize-BundlePath` (prepends tool dirs + sets `PYTHONUTF8=1`),
  `Get-BundleRoot`, `Resolve-SkillBaseline`, and `Test-BundleMcpServers`
  (`setup/mcp.json.template` is the single source of truth for the expected MCP set; leaf-name
  normalization means gallery `owner/name` installs don't read as missing). Don't re-inline these.
- **Keep CI-parsed `.ps1` ASCII-only** — CI runs `pwsh` (UTF-8) while local runs Windows
  PowerShell 5.1 (ANSI on a BOM-less file), so a literal em-dash or emoji in a count-check regex
  behaves differently across them and breaks matching. Use `.` to match a dash in those regexes.
  Build non-ASCII replacement text from code points (e.g. `[char]0x2014`) rather than literals.
- **SKILL.md reads/writes must use explicit UTF-8** — `Get-Content`/`Set-Content` round-trip
  through the console code page on this host and corrupt non-ASCII text. `install-skill.ps1` and
  `repair-skill-frontmatter.ps1` use `[System.IO.File]` with `UTF8Encoding($false)`; follow that.
- **Frontmatter contract** — `skills-ref validate` allows only `name`, `description`, `license`,
  `compatibility`, `metadata`, `allowed-tools` at top level, and `name` must equal the skill folder
  name. `install-skill.ps1` nests Claude-only keys under `metadata:` and aligns `name` in the
  source `install-skill.ps1`; the older `bin/install-skill.ps1` does not, so keep installs on the
  canonical helper. `skills-ref` is advisory; `skillspector` exit 0 is the hard gate (1 = block,
  2 = error).
- **Suppression baselines are required for reviewed skills** — a bare `skillspector scan`
  re-blocks them. `install-skill.ps1` and the audit scripts pass `--baseline`, resolving in order:
  explicit `-BaselinePath` → `baselines/<name>.baseline.yaml` → `~/dev/baselines/<name>...` →
  `$env:SKILL_BASELINES_DIR`. If a skill shows an unexpected `do_not_install`, check for a baseline
  before assuming the scanner disagrees.
- **Two fork names intentionally differ from upstream** — `install-skill.ps1` clones
  `JZKK720/<last-path-segment>`, but `tech-leads-club/agent-skills` → `tech-leads-club-agent-skills`
  and `openai/skills` → `openai-skills`, because the naive names collide with other active mirrors.
  Don't "simplify" them.
- **`install-missing-skills.ps1 -WhatIf` is NOT a dry run** — `-WhatIf` only gates the refresh path;
  the install path shells out to `install-skill.ps1` with no propagation and really installs. To
  preview, read `skills-list.csv` directly — the rows are the plan. Also `-Refresh` only rewrites
  `SKILL.md` (not auxiliary files), skips `local/*` rows and the protected hand-port list, never
  re-runs the security gate, and preserves an installed `argument-hint:` line. To pick up upstream
  auxiliary files or a whole-tree change, use `setup\install-skill.ps1` (or the installer).
- **Upstream sync semantics** — [../bin/sync-fork-upstreams.ps1](../bin/sync-fork-upstreams.ps1)
  fetches `--depth 1 --no-tags` and fast-forwards, falling back to `reset --hard upstream/<branch>`
  for shallow clones with no common ancestor (refuses dirty tracked worktrees). Mirrors without
  `.git` are skipped/static; `graphify` needs manual branch review (`v4` vs `v8`); `caveman` is
  expected to diverge; unmapped dirs are silently skipped, so update `$upstreamMap`. Do not remove
  `--depth 1` (unshallowing balloons the mirrors).
- **Installer skips already-present skills** — Phase 4 does `if (Test-Path $destDir) { skip }`, so
  changing a source row or a skill's files does not update an existing install; rerun
  `install-skill.ps1` explicitly or use the refresh path. Phase 5 merges template servers into an
  existing `mcp.json` and preserves unrelated existing servers; it does not prune stale entries.
- **`>nul 2>nul` hides clone failures** — when adding a clone line to the installer, confirm the
  variable is `"$var"` (a backtick before `$` makes it a literal `$var` argument) and that the
  directory actually appears afterward.
- **Generated reports live in `~/dev/upstream/`, not the repo** — don't commit new audit output.
  The old `upstream/AUDIT_REPORT.md`-style files tracked here are historical governance artifacts;
  runtime reports and scan logs belong under `~/dev/upstream/` (or the configured out dir).

## Where to look next

- [../AGENTS.md](../AGENTS.md) — the deep operational playbook (phase-by-phase installer surface,
  dated-fix rationale, the full verification routine and counter reconciliations).
- [../setup/SETUP_GUIDE.md](../setup/SETUP_GUIDE.md) — installer phases, prerequisites, security
  model, and the SkillSpector blocked-skills table.
- [../CHANGELOG.md](../CHANGELOG.md) — dated record of fixes; cite it, don't restate it.
- `graphify` — when `graphify-out/graph.json` exists, prefer `graphify query "<question>"` (and
  `graphify path`/`graphify explain`) over broad grep for architecture/relationship questions;
  `/graphify` in Copilot Chat builds or refreshes the graph.
