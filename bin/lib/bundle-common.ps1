<#
Shared helpers for the bundle's audit/verify scripts.

Dot-source from a sibling script:
  . (Join-Path $PSScriptRoot 'lib\bundle-common.ps1')

These consolidate logic that was previously copy-pasted across verify-state.ps1,
validate-mcp.ps1 and check-mcp-cmds.ps1 (PATH prelude, MCP template cross-check and the
gallery-tolerant name normalization). Keep behavior identical when refactoring callers.
#>

# Prepend the tool install locations to PATH for this process. Mirrors the prelude the
# standalone verify scripts each set inline. The witr entry is optional and harmless if absent.
# worktrunk (winget) installs `git-wt`/`wt` into a versioned package dir that the installer
# adds to the *persisted user* PATH; a fresh non-login shell does not pick that up, so the
# package dir is globbed here (winget embeds the source in the folder name, so it is not a
# stable literal).
function Initialize-BundlePath {
  $env:PATH = "$env:USERPROFILE\.local\bin;$env:USERPROFILE\.bun\bin;$env:APPDATA\npm;$env:LOCALAPPDATA\Programs\witr;$env:PATH"
  $worktrunk = Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages') -Directory -Filter 'max-sixty.worktrunk*' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($worktrunk -and $env:PATH -notlike "*$($worktrunk.FullName)*") {
    $env:PATH = "$($worktrunk.FullName);$env:PATH"
  }
  $env:PYTHONUTF8 = '1'
}

# Locate the bundle repo root by walking up from a script directory until setup\skills-list.csv
# is found. Returns $null when no repo root is in scope (e.g. a bare deployed helper).
function Get-BundleRoot([string]$StartDir) {
  $dir = $StartDir
  while ($dir) {
    if (Test-Path (Join-Path $dir 'setup\skills-list.csv')) { return $dir }
    $parent = Split-Path $dir -Parent
    if (-not $parent -or $parent -eq $dir) { return $null }
    $dir = $parent
  }
  return $null
}

# Normalize an MCP server key to a comparable leaf name. A server installed from the MCP
# gallery is keyed "owner/name" (e.g. "firecrawl/firecrawl-mcp-server") while the template keys
# it by short name ("firecrawl"); comparing normalized leaves treats them as the same server.
function Get-NormalizedMcpName([string]$Name) {
  $leaf = ($Name -split '/')[-1]
  return ($leaf -replace '[^a-z0-9]', '').ToLowerInvariant()
}

# Read the bundle's expected MCP server set from setup/mcp.json.template (the single source of
# truth). Returns an empty array when the template is absent.
function Get-BundleMcpServers([string]$RepoRoot) {
  if (-not $RepoRoot) { return @() }
  $tpl = Join-Path $RepoRoot 'setup\mcp.json.template'
  if (-not (Test-Path $tpl)) { return @() }
  return @((Get-Content $tpl -Raw | ConvertFrom-Json).servers.PSObject.Properties.Name)
}

# Claude-Code-only frontmatter keys that `skills-ref validate` rejects at top level. Nesting
# them under `metadata:` keeps the value for Claude Code while the frontmatter stays spec-valid.
# Mirrors $script:ClaudeOnlyFrontmatterKeys in setup/install-skill.ps1 — keep both in sync.
$script:ClaudeOnlyFrontmatterKeys = @(
  'argument-hint', 'disable-model-invocation', 'user-invocable', 'user_invocable',
  'version', 'origin', 'tools', 'tags', 'triggers', 'mutating', 'writes_pages', 'writes_to',
  'hooks', 'allowed_tools', 'license_url', 'model'
)

# Normalize Claude-Code-only frontmatter keys under `metadata:` so the text passes
# `skills-ref validate`. Pure text function: the refresh path uses it so a content refresh
# from a git mirror cannot reintroduce a top-level `user_invocable:` the installer nests.
function Repair-SkillFrontmatterText {
  param([string]$Text, [string]$ExpectedName)

  $utf8 = New-Object System.Text.UTF8Encoding($false)
  $lines = $Text -split "\r?\n"
  if (-not $lines -or $lines[0].TrimEnd() -ne '---') { return $Text }

  $end = -1; $seen = 0
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i].TrimEnd() -eq '---') { $seen++; if ($seen -eq 2) { $end = $i; break } }
  }
  if ($end -lt 0) { return $Text }

  $moved = @(); $keep = @(); $i = 0
  while ($i -lt $end) {
    $hit = $null
    foreach ($k in $script:ClaudeOnlyFrontmatterKeys) {
      if ($lines[$i] -match "^$([regex]::Escape($k)):") { $hit = $k; break }
    }
    if ($hit) {
      $block = @($lines[$i] -replace "^$([regex]::Escape($hit)):", "  $hit`:")
      $i++
      while ($i -lt $end -and $lines[$i] -match '^\s+\S') { $block += "  $($lines[$i])"; $i++ }
      $moved += $block
    } else { $keep += $lines[$i]; $i++ }
  }
  if ($moved.Count -eq 0) { return $Text }

  $metaIdx = -1
  for ($k = 0; $k -lt $keep.Count; $k++) { if ($keep[$k] -match '^metadata:') { $metaIdx = $k; break } }
  if ($metaIdx -ge 0) {
    $j = $metaIdx + 1
    while ($j -lt $keep.Count -and $keep[$j] -match '^\s+\S') { $j++ }
    $keep = @($keep[0..($j-1)]) + $moved + @($keep[$j..($keep.Count-1)])
  } else {
    $keep = $keep + @('metadata:') + $moved
  }

  $final = @(); $seenLines = @{}; $inMeta = $false
  foreach ($l in $keep) {
    if ($l -match '^metadata:') { $inMeta = $true }
    elseif ($l -match '^\S') { $inMeta = $false }
    if ($inMeta -and $l -match '^\s+\S') {
      $norm = $l.Trim()
      if ($seenLines.ContainsKey($norm)) { continue }
      $seenLines[$norm] = $true
    }
    $final += $l
  }

  if ($ExpectedName) {
    for ($k = 0; $k -lt $final.Count; $k++) {
      if ($final[$k] -match '^name:\s*(.+?)\s*$') {
        if ($Matches[1] -ne $ExpectedName) { $final[$k] = "name: $ExpectedName" }
        break
      }
    }
  }

  return (($final + $lines[$end..($lines.Count - 1)]) -join "`n")
}

# Locate the suppression baseline for a skill, mirroring install-skill.ps1's precedence:
# explicit path, then <repoRoot>\baselines\<name>.baseline.yaml, then ~/dev/baselines (the
# deployed copy), then $env:SKILL_BASELINES_DIR. Returns $null when none applies. Audit scripts
# must pass this to 'skillspector scan --baseline' or a reviewed skill shows a false do_not_install.
function Resolve-SkillBaseline([string]$Name, [string]$RepoRoot, [string]$Explicit) {
  if ($Explicit) { return (Resolve-Path -LiteralPath $Explicit -ErrorAction SilentlyContinue).Path }
  $candidates = @()
  if ($RepoRoot) { $candidates += (Join-Path $RepoRoot "baselines\$Name.baseline.yaml") }
  $candidates += "$env:USERPROFILE\dev\baselines\$Name.baseline.yaml"
  if ($env:SKILL_BASELINES_DIR) { $candidates += (Join-Path $env:SKILL_BASELINES_DIR "$Name.baseline.yaml") }
  return ($candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1)
}

# Compare the live MCP config against the template's expected set.
# Returns a hashtable @{ Ok; Missing; Wanted; Live; LiveNorm }.
function Test-BundleMcpServers([string]$McpPath, [string]$RepoRoot) {
  $wanted = Get-BundleMcpServers $RepoRoot
  $result = @{ Ok = $false; Missing = @(); Wanted = $wanted; Live = @(); LiveNorm = @() }
  if (-not (Test-Path $McpPath)) { return $result }
  try { $m = Get-Content $McpPath -Raw | ConvertFrom-Json } catch { return $result }

  $live = @($m.servers.PSObject.Properties.Name)
  $liveNorm = @($live | ForEach-Object { Get-NormalizedMcpName $_ })
  $result.Live = $live
  $result.LiveNorm = $liveNorm

  if ($wanted.Count -eq 0) { $result.Ok = $true; return $result }  # no template = nothing to assert
  $missing = @()
  foreach ($w in $wanted) {
    $wn = Get-NormalizedMcpName $w
    if (@($liveNorm | Where-Object { $_ -eq $wn -or $_ -like "*$wn*" }).Count -eq 0) { $missing += $w }
  }
  $result.Missing = $missing
  $result.Ok = ($missing.Count -eq 0)
  return $result
}
