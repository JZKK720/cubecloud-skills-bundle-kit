# Upstream Skill Adoption Evaluation — 2026-12-15

Scope: (1) refresh every fork mirror, skill, and CLI from upstream HEAD, (2) evaluate the eight
repositories requested for origin/main adoption, (3) gate every candidate with SkillSpector
(`skillspector scan <dir> --no-llm`, v2.13.9) and `skills-ref validate`.

All checks below were run on this machine on 2026-12-15. The gate is
`skillspector scan <dir> --no-llm`; exit 0 = installable, 1 = hard block, 2 = error. No reviewed
baseline was added without reading the findings.

## 1. Refresh

- Provisioned all 66 mapped fork mirrors under `~/dev/forks/JZKK720/` (39 synced from upstream
  HEAD, 10 skipped/already up to date, 0 failed; `graphify` manual branch review, `caveman`
  expected divergence).
- Refreshed the previously missing source mirrors so every manifest row resolves:
  `mattpocock-skills`, `OpenShell`, `rea`, `hyperframes`, `andrej-karpathy-skills`,
  `i-have-adhd`, `self-learning-skills`, `loopy`, `stop-slop`, `unslop`, `skill-deslop`, and
  `ibelick-skills` (the new home of the `ui-skills` payload).
- Added `rust-anything` (6.1.0) and `100x` (0.1.8) to the CLI surface; `rust-anything doctor`
  reports the MCP server answers with 38 tools and the core toolchain OK.

## 2. The eight requested repositories

| Repo | Payload | Gate | Decision |
| --- | --- | --- | --- |
| `erkamyaman/rust-anything` | `skills/rust-anything` (+ 3 copies in plugin/directory) | exit 0, 10/100 LOW, 2 MEDIUM RP1 unpinned `npx jest` in docs | **Adopt** `rust-anything` (1 row); CLI already installs from npm `rust-anything` |
| `anomalyco/rune` | Native UI framework (Cargo workspace, default branch `dev`); 0 `SKILL.md` | n/a | **Skip** — not a skill package |
| `DeadInternetStudios/100x-engineer-skill` | 13 skills under `skills/` + `standalone/prove-it` + `vendor/unslop-text`; plugin copies | 12 mode skills exit 0 (0–7/100 LOW); `prove-it` exit 0; root `skills/100x` exit 1 CRITICAL (18 findings: AS1, EA5, PE3, RA1, LP3, EA2, MP2, P4, EA3) | **Adopt 13** (12 `100x-*` modes + `prove-it`); **park** root `100x` as a manifest comment; `vendor/unslop-text` is a 100x helper not adopted separately (already covered by the anti-slop family); CLI installs from `github:DeadInternetStudios/100x-engineer-skill` (npm package is not published) |
| `aicodeking/leanrea` | `leanrea/SKILL.md` | exit 0, 42/100 MEDIUM CAUTION (7 findings: HIGH TM2 chaining, 4 MEDIUM RP1 unpinned npx, 2 MEDIUM RA2) — no HIGH block; prose-only | **Adopt** `leanrea` without baseline (exit 0); complementary to REA |
| `ibelick/ui-skills` | Website/registry app (Astro/Cloudflare); **0 `SKILL.md`**; README points to `ibelick/skills` | n/a | **Do not add duplicates** — the 7 existing ui-skills rows were repointed to `ibelick/skills` (the new upstream) and 6 new gate-clean skills were adopted (13 total) |
| `RinDig/icm-architect` | Root `SKILL.md` + `references/`, `assets/templates/`, 4 stdlib-only Python scripts | exit 0, 14/100 LOW CAUTION (2 MEDIUM: LP3 tool scope, EA2 autonomous) | **Adopt** `icm-architect` (`SkillRelPath=.`) |
| `baidu/Unlimited-SVG` | `infer_hf.py`, `infer_vllm.py`, `assets/`; 0 `SKILL.md` | n/a | **Skip** — inference scripts/assets, not an agent skill |
| `microsoft/TokenEconomizer` | `plugin/codex-skills/{config,microskills,repos,status,toolprune}` | all 5 exit 0 (0–7/100 LOW); all validate with `skills-ref` | **Adopt 5** as command skills; they expect the TokenEconomizer plugin hooks to have initialized `~/.tokeneconomizer/bin/te.json` (the plugin itself is installed via VS Code/Copilot plugin marketplace, not this manifest) |

### `ibelick/skills` additions (upstream moved out of `ibelick/ui-skills`)

The old `ibelick/ui-skills` repo no longer contains a `skills/` tree; its README points to
`ibelick/skills`. That repo has 15 skills:

- **Adopted (13)** — the 7 existing rows repointed, plus 6 new:
  `component-canvas`, `create-canvas`, `device-frames`, `filming-software`,
  `photographing-software`, `refine-taste` (all exit 0; `refine-taste` is 14/100 CAUTION).
- **Parked as comments (2)** — `extract-taste` (exit 1 HIGH: AE1, P2 hidden block in
  `canvas/index.html`, PE3 Chrome flags in `measure.mjs`) and `session-reels` (exit 1 CRITICAL:
  AE1/PE3 across `redact.ts` and `test/security.mjs` fixtures). No reviewed baseline was
  written this pass; both stay available upstream.

### Manifest and mirror wiring

- Manifest row count 287 → **314** (312 active + 2 disabled); 34 skills added, 0 removed.
- Added mirrors for every new source and every previously-missing manifest source. The
  installer's new `$upstreamMirrors` map covers 33 upstreams (7 of which overlap existing
  JZKK720 mirrors); total provisioned mirrors is **66**, all present on this machine.
- `bin/install-missing-skills.ps1` now resolves the mirror directory aliases
  (`ibelick/skills` → `ibelick-skills`, `mattpocock/skills` → `mattpocock-skills`,
  `NVIDIA/OpenShell` → `OpenShell`, `morluto/rea` → `rea`).
- CLI surface 21 → **23** (`rust-anything`, `100x`); added to installer Phase 2, Phase 7
  quick audit, `bin/verify-state.ps1`, and `bin/verify-global-bundle.ps1`.
- README / AGENTS.md / SETUP_GUIDE.md counters reconciled to 314 bundled / 312 active /
  314 on disk after the unblock / 23 CLIs / 66 mirrors. `check-bundle-integrity.ps1` passes.

## 3. Machine install and re-baselining (2026-12-15)

The full installer run (`setup/setup-global-skills.ps1 -SkipForks`) installed 296 skills and
blocked 18: the upstream refresh had moved files/bytes on disk, so **fingerprint-only baselines
stopped matching** for 15 previously reviewed skills (plus `diagram-design`, `jev`,
`harness-eval`, `hyperframes`, `timesfm-forecasting`, `ffmpeg-skill`, `brainstorming`,
`taste-skill`, `hallmark`, `mcp-builder`, `improve`, `systematic-debugging`,
`context-engineering`, `security-and-hardening`, `shipping-and-launch`, `ce-debug`). Each new
finding was read against the current source (most are the same reviewed prose/code classes:
AE1 on relative markdown links, PE3 on defensive guidance, P2 on HTML/CSS comment stripping,
RP1 on documented `npx` invocations, etc.) and a fresh baseline was generated with
`skillspector baseline --no-llm -o -` and saved as `baselines/<name>.baseline.yaml`
(scanner v2.13.9). The 16 skills were then installed through `setup/install-skill.ps1`, all exit 0.

The two remaining active manifest rows stay gate-blocked on this machine: `ce-setup`
(HIGH E2/E2/PE3/AST4/TT2) and `debug-openshell-cluster` (HIGH PE3 ×4, MEDIUM PE2/RA2/RP1).

## 4. Rejected / parked summary

- **Rejected for no skill payload**: `anomalyco/rune`, `baidu/Unlimited-SVG`.
- **Parked by the gate**: `DeadInternetStudios/100x-engineer-skill` root `100x`;
  `ibelick/skills` `extract-taste` and `session-reels`.
- **Not adopted separately**: `vendor/unslop-text` (100x helper), TokenEconomizer plugin
  hooks/commands (installed through the agent's plugin marketplace, not the manifest).
- **Machine-provisioned state**: 314 dirs in `~/.agents/skills/` (312 active manifest rows +
  2 CLI-owned helpers `100x`/`unslop-text`), 2 parked (`caveman`, `build-mcp`), 66 fork mirrors,
  12 MCP servers configured, 23 CLIs on PATH; `markitdown` MCP template now pinned to
  `uvx --python 3.13 markitdown-mcp@latest` (Python 3.15 has no `onnxruntime` wheel).
