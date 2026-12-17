# MCP entrypoint smoke test - deterministic command probes for each MCP server.
# This intentionally avoids long-lived daemon startup paths that can hang on Windows.
. (Join-Path $PSScriptRoot 'lib\bundle-common.ps1')
Initialize-BundlePath
$reportFile = "$env:USERPROFILE\dev\upstream\MCP_SMOKE_TEST.md"
$runId = "{0}_{1}" -f (Get-Date -Format "yyyyMMdd_HHmmss"), $PID
$reportDir = Split-Path -Parent $reportFile
if (-not (Test-Path $reportDir)) { New-Item -ItemType Directory -Path $reportDir -Force | Out-Null }
$results = @()

# A dead proxy in the parent shell makes every npx/uvx/npm probe die with
# "error sending request for url (...)" before the package manager reaches the registry - and
# makes `npm view` and `npx -y` hang until the timeout. That is an environment fault, not a
# server fault, so drop the proxy for the probes when it cannot be reached. Only the probes are
# affected; nothing is written back to the user's environment. Kept in step with full-audit.ps1,
# which had the same blind spot. Verified 2026-11-02.
$proxyOverride = $false
$proxyToTest = if ($env:HTTPS_PROXY) { $env:HTTPS_PROXY } elseif ($env:HTTP_PROXY) { $env:HTTP_PROXY } else { $null }
if ($proxyToTest) {
  try {
    $u = [System.Uri]$proxyToTest
    $tcp = New-Object System.Net.Sockets.TcpClient
    $connected = $tcp.ConnectAsync($u.Host, $u.Port).Wait(1500)
    $tcp.Close()
    if (-not $connected) {
      $proxyOverride = $true
      $results += "| _environment_ | WARN | proxy '$proxyToTest' unreachable - probes ran with it dropped |"
    }
  } catch {
    $proxyOverride = $true
    $results += "| _environment_ | WARN | proxy '$proxyToTest' unusable - probes ran with it dropped |"
  }
}
if ($proxyOverride) {
  $env:HTTP_PROXY = ''
  $env:HTTPS_PROXY = ''
  $env:ALL_PROXY = ''
  $env:NO_PROXY = '*'
}

$servers = @(
  @{name="markitdown"; cmd="python"; args="`"$PSScriptRoot\mcp-handshake-probe.py`" 120 uvx --python 3.13 markitdown-mcp@latest"; timeout=150},
  @{name="skillspector"; cmd="skillspector"; args="--help"; timeout=15},
  @{name="firecrawl"; cmd="npm"; args="view firecrawl-mcp version"; timeout=15},
  @{name="scrapling"; cmd="scrapling"; args="mcp --help"; timeout=15},
  @{name="gbrain"; cmd="gbrain"; args="serve --help"; timeout=15},
  @{name="graphify"; cmd="graphify-mcp"; args="--help"; timeout=15},
  @{name="headroom"; cmd="headroom"; args="mcp serve --help"; timeout=15},
  # The old probe spawned %APPDATA%\npm\loop-mcp-server.cmd, which does not exist: the template
  # launches `npx -y @cobusgreyling/loop-mcp-server@1.0.0`. Probe the real command with a real
  # initialize, so this cannot pass/fail on a stale path.
  @{name="loop-engineering"; cmd="python"; args="`"$PSScriptRoot\mcp-handshake-probe.py`" 120 npx -y @cobusgreyling/loop-mcp-server@1.0.0"; timeout=150},
  # `serve --help` only imports the CLI layer and exits 0 even when the MCP server cannot
  # start (fastmcp missing). Probe the real server with an initialize + tools/list handshake.
  @{name="watch-skill"; cmd="python"; args="`"$PSScriptRoot\mcp-handshake-probe.py`" 120 watch-skill serve"; timeout=150},
  @{name="wigolo"; cmd="npx"; args="-y wigolo --help"; timeout=20},
  @{name="skillopt"; cmd="python"; args="`"$PSScriptRoot\skillopt-mcp-probe.py`""; timeout=20},
  # A stdio MCP server never answers `--help`; it blocks on stdin, so that probe could only
  # ever time out and report a false FAIL. Use a real JSON-RPC initialize + tools/list, which
  # also names the actual cause when it fails (e.g. an unsupported Node version).
  @{name="rea"; cmd="python"; args="`"$PSScriptRoot\mcp-handshake-probe.py`" 150 npx -y rea-agents@latest mcp"; timeout=180}
)

foreach ($s in $servers) {
  Write-Output ("[SMOKE] {0} (timeout={1}s)" -f $s.name, $s.timeout)
  # A server may pin its own PATH in mcp.json.template (rea does: the Machine PATH entry
  # C:\Program Files\nodejs shadows the User PATH on Windows, so a user-scoped newer Node would
  # otherwise be invisible). Probe with that same PATH, or the smoke test measures the shell's
  # Node and reports a false FAIL for a server that starts fine inside VS Code.
  $serverEnvPrefix = ''
  $tplForServer = Join-Path (Get-BundleRoot $PSScriptRoot) 'setup\mcp.json.template'
  if ($tplForServer -and (Test-Path $tplForServer)) {
    try {
      $tplJson = Get-Content $tplForServer -Raw | ConvertFrom-Json
      $pinned = $tplJson.servers.$($s.name).env.PATH
      if ($pinned) {
        $resolved = $pinned -replace '\$\{env:PATH\}', $env:PATH
        $serverEnvPrefix = "set `"PATH=$resolved`" && "
      }
    } catch { }
  }
  $outFile = Join-Path $env:TEMP "mcpfinal_$($s.name)_$runId`_out.log"
  $errFile = Join-Path $env:TEMP "mcpfinal_$($s.name)_$runId`_err.log"
  if (Test-Path $outFile) { Remove-Item $outFile -Force -ErrorAction SilentlyContinue }
  if (Test-Path $errFile) { Remove-Item $errFile -Force -ErrorAction SilentlyContinue }
  
  $fullCmd = if ($s.args -and $s.args.Length -gt 0) { "$($s.cmd) $($s.args)" } else { "$($s.cmd)" }
$fullCmd = $serverEnvPrefix + $fullCmd
  
  $proc = Start-Process -FilePath "cmd.exe" -ArgumentList "/c $fullCmd > `"$outFile`" 2> `"$errFile`"" -PassThru -WindowStyle Hidden
  $timedOut = $false
  $deadline = [DateTime]::UtcNow.AddSeconds($s.timeout)
  while (-not $proc.HasExited -and [DateTime]::UtcNow -lt $deadline) {
    [void]$proc.WaitForExit(250)
  }
  if (-not $proc.HasExited) { $timedOut = $true }

  if ($timedOut) {
    # Probe timed out = FAIL for deterministic smoke behavior.
    try { $proc.Kill() } catch {}
    $outSize = if (Test-Path $outFile) { (Get-Item $outFile).Length } else { 0 }
    $errSize = if (Test-Path $errFile) { (Get-Item $errFile).Length } else { 0 }
    $results += "| $($s.name) | FAIL | Timed out after $($s.timeout)s (out=${outSize}B, err=${errSize}B) |"
  } else {
    $exitCode = if ($null -ne $proc.ExitCode) { $proc.ExitCode } else { -1 }
    $outSize = if (Test-Path $outFile) { (Get-Item $outFile).Length } else { 0 }
    $errSize = if (Test-Path $errFile) { (Get-Item $errFile).Length } else { 0 }
    $errFirst = if (Test-Path $errFile) { (Get-Content $errFile -First 2 -ErrorAction SilentlyContinue) -join " | " } else { "" }
    $outFirst = if (Test-Path $outFile) { (Get-Content $outFile -First 1 -ErrorAction SilentlyContinue) } else { "" }
    if ($errFirst.Length -gt 100) { $errFirst = $errFirst.Substring(0,100) + "..." }
    # The handshake probes (mcp-handshake-probe.py, skillopt-mcp-probe.py) report their verdict on
    # STDOUT as MCP_OK / MCP_FAIL:<cause>. Grade on that contract first: a failed handshake exits
    # non-zero with an EMPTY stderr, so the stderr heuristic below scored a dead server as PASS.
    if ($outFirst -match '^MCP_OK\b') {
      $detail = ($outFirst -replace '^MCP_OK\s*','')
      if ($detail.Length -gt 100) { $detail = $detail.Substring(0,100) + "..." }
      $results += "| $($s.name) | PASS | Handshake OK: ${detail} |"
    } elseif ($outFirst -match '^MCP_FAIL') {
      $detail = ($outFirst -replace '^MCP_FAIL:?','')
      if ($detail.Length -gt 110) { $detail = $detail.Substring(0,110) + "..." }
      $results += "| $($s.name) | FAIL | $detail |"
    } elseif ($exitCode -ne 0 -and $errFirst -match "(?i)error|traceback|fatal|exception|cannot find|not recognized|not found") {
      $results += "| $($s.name) | FAIL | Exit ${exitCode}: ${errFirst} |"
    } else {
      $results += "| $($s.name) | PASS | Probe exit ${exitCode} (out=${outSize}B, err=${errSize}B): ${errFirst} |"
    }
  }
  if ($null -ne $proc) { $proc.Close() }
}

$report = @()
$report += "# MCP Daemon Smoke Test Results"
$report += ""
$report += "Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
$report += ""
$report += "Each MCP server entrypoint was probed with a deterministic timeout."
$report += ""
$report += "| Server | Verdict | Detail |"
$report += "|---|---|---|"
$report += $results
$report += ""
$passN = ($results | Where-Object { $_ -match "\| PASS \|" }).Count
$failN = ($results | Where-Object { $_ -match "\| FAIL \|" }).Count
$report += "**PASS: $passN | FAIL: $failN**"

$report | Out-File -FilePath $reportFile -Encoding UTF8
Write-Output "MCP smoke test report: $reportFile"
Write-Output "PASS=$passN FAIL=$failN"