<#
.SYNOPSIS
  Installs Socratic mode globally (user-level, not per project) on Windows.

.EXAMPLE
  .\install.ps1              # every harness whose config dir already exists
  .\install.ps1 claude       # Claude Code only  -> $env:CLAUDE_CONFIG_DIR or ~\.claude
  .\install.ps1 opencode     # OpenCode only     -> $env:XDG_CONFIG_HOME\opencode or ~\.config\opencode
  .\install.ps1 codex        # Codex only        -> $env:CODEX_HOME or ~\.codex, skills in ~\.agents\skills
  .\install.ps1 hermes       # Hermes only       -> $env:HERMES_HOME, ~\.hermes or $env:LOCALAPPDATA\hermes
  .\install.ps1 pi           # Pi only           -> $env:PI_CODING_AGENT_DIR or ~\.pi\agent
  .\install.ps1 copilot      # GitHub Copilot    -> $env:COPILOT_HOME or ~\.copilot, Visual Studio agent in ~\.github\agents

  If scripts are blocked by execution policy, run:
  powershell -ExecutionPolicy Bypass -File .\install.ps1
#>
param(
  [ValidateSet('all', 'claude', 'opencode', 'codex', 'hermes', 'pi', 'copilot')]
  [string]$Target = 'all'
)

$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$utf8NoBom = New-Object System.Text.UTF8Encoding $false

function Fail([string[]]$Lines) {
  Write-Host ''
  foreach ($line in $Lines) { Write-Host $line -ForegroundColor Red }
  exit 1
}

function Copy-Tree([string]$From, [string]$To) {
  if (-not (Test-Path -LiteralPath $From)) { Fail "Missing source folder: $From" }
  New-Item -ItemType Directory -Force -Path $To | Out-Null
  # -Force: on macOS and Linux, folders like .agents count as hidden and would be skipped.
  Get-ChildItem -LiteralPath $From -Recurse -File -Force | ForEach-Object {
    $rel = $_.FullName.Substring($From.Length).TrimStart('\', '/')
    $target = Join-Path $To $rel
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
    # Keep whatever the person customised before we overwrite it. Line endings alone
    # don't count as an edit.
    if (Test-Path -LiteralPath $target) {
      $mine = [System.IO.File]::ReadAllText($target).Replace("`r", '')
      $theirs = [System.IO.File]::ReadAllText($_.FullName).Replace("`r", '')
      if ($mine -cne $theirs) {
        # Never overwrite an older backup: a second edit would destroy the first one.
        if (Test-Path -LiteralPath "$target.bak") {
          Write-Host "  replaced your edited $rel; older copy still in $rel.bak"
        } else {
          Copy-Item -LiteralPath $target -Destination "$target.bak" -Force
          Write-Host "  kept your edited $rel as $rel.bak"
        }
      }
    }
    Copy-Item -LiteralPath $_.FullName -Destination $target -Force
  }
}

# A source file with LF endings. ReadAllText already drops the BOM.
function Get-Clean([string]$Path) {
  return [System.IO.File]::ReadAllText($Path).Replace("`r`n", "`n")
}

# Every prompt has a single source in shared/. Each harness folder holds a manifest,
# prompts.tsv, that says where each prompt goes and which harness-specific header and
# tail wrap it. Rows have the columns: kind, destination, header, tail.
#   kind         tutor, researcher or reflect (shared\<kind>.md), or file to copy the
#                header verbatim
#   destination  relative to the config dir, or to your home when it starts with ~/
#   header/tail  files in the harness folder; - for none
# A .toml destination is closed with ''' after the tail, so its header must end by
# opening a ''' literal string.
function Install-Harness([string]$Name, [string]$ConfigDir) {
  $dir = Join-Path (Join-Path $here 'harnesses') $Name
  $manifest = Join-Path $dir 'prompts.tsv'
  if (-not (Test-Path -LiteralPath $manifest)) { Fail "Missing manifest: $manifest" }
  $stage = Join-Path ([System.IO.Path]::GetTempPath()) ("socratic-" + [guid]::NewGuid())
  try {
    foreach ($row in (Get-Clean $manifest) -split "`n") {
      if ($row -eq '' -or $row.StartsWith('#')) { continue }
      $kind, $dst, $header, $tail = $row -split "`t"
      $headerPath = if ($header) { Join-Path $dir $header } else { '' }
      if (-not $dst -or -not $headerPath -or -not (Test-Path -LiteralPath $headerPath)) {
        Fail "Bad row in ${manifest}: $row"
      }
      $out = if ($dst.StartsWith('~/')) { Join-Path (Join-Path $stage 'home') $dst.Substring(2) }
             else { Join-Path (Join-Path $stage 'config') $dst }
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $out) | Out-Null

      if ($kind -eq 'file') {
        $text = Get-Clean $headerPath
      } else {
        $bodyPath = Join-Path (Join-Path $here 'shared') "$kind.md"
        # An empty body would install a mode with no instructions in it.
        if (-not (Test-Path -LiteralPath $bodyPath) -or (Get-Clean $bodyPath).Trim() -eq '') {
          Fail "Missing or empty prompt: $bodyPath"
        }
        $body = Get-Clean $bodyPath
        if ($dst.EndsWith('.toml') -and $body.Contains("'''")) {
          Fail "$bodyPath contains ''', which would end the TOML string in $dst."
        }
        $text = (Get-Clean $headerPath) + "`n" + $body
        if ($tail -and $tail -ne '-') {
          $tailPath = Join-Path $dir $tail
          if (-not (Test-Path -LiteralPath $tailPath)) { Fail "Missing tail: $tailPath" }
          $text += "`n" + (Get-Clean $tailPath)
        }
        if ($dst.EndsWith('.toml')) { $text += "'''`n" }
      }
      [System.IO.File]::WriteAllText($out, $text.Replace('{{config_dir}}', $ConfigDir), $utf8NoBom)
    }
    $staged = Join-Path $stage 'config'
    if (Test-Path -LiteralPath $staged) { Copy-Tree $staged $ConfigDir }
    $staged = Join-Path $stage 'home'
    if (Test-Path -LiteralPath $staged) { Copy-Tree $staged $HOME }
  } finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
  }
}

function Get-ConfigDir([string]$Harness) {
  switch ($Harness) {
    'claude' { if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' } }
    'opencode' {
      $base = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { Join-Path $HOME '.config' }
      Join-Path $base 'opencode'
    }
    'codex' { if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' } }
    'hermes' {
      # Native Windows Hermes lives in %LOCALAPPDATA%\hermes; WSL-style setups use ~\.hermes.
      if ($env:HERMES_HOME) { $env:HERMES_HOME }
      elseif (Test-Path -LiteralPath (Join-Path $HOME '.hermes')) { Join-Path $HOME '.hermes' }
      else { Join-Path $env:LOCALAPPDATA 'hermes' }
    }
    'pi' { if ($env:PI_CODING_AGENT_DIR) { $env:PI_CODING_AGENT_DIR } else { [System.IO.Path]::Combine($HOME, '.pi', 'agent') } }
    'copilot' { if ($env:COPILOT_HOME) { $env:COPILOT_HOME } else { Join-Path $HOME '.copilot' } }
  }
}

$installed = 0
foreach ($h in 'claude', 'opencode', 'codex', 'hermes', 'pi', 'copilot') {
  if ($Target -ne 'all' -and $Target -ne $h) { continue }
  $dest = Get-ConfigDir $h
  if ($Target -eq 'all' -and -not (Test-Path -LiteralPath $dest)) {
    Write-Host "Skipping ${h}: $dest not found (run '.\install.ps1 $h' to install anyway)"
    continue
  }
  switch ($h) {
    'claude' {
      Install-Harness 'claude-code' $dest
      Write-Host "Claude Code: installed in $dest (pick 'Socratic' in /config, or type /socratic)"
    }
    'opencode' {
      Install-Harness 'opencode' $dest
      Write-Host "OpenCode: installed in $dest (press Tab to switch to 'socratic')"
      if (-not $env:OPENCODE_ENABLE_EXA) {
        Write-Host "  Note: OpenCode's websearch needs OPENCODE_ENABLE_EXA=1 unless you use OpenCode Zen models."
        Write-Host "  To set it permanently: setx OPENCODE_ENABLE_EXA 1   (then open a new terminal)"
      }
    }
    'codex' {
      Install-Harness 'codex' $dest
      Write-Host "Codex: installed in $dest and ~\.agents\skills (run 'codex --profile socratic', or type `$socratic)"
    }
    'hermes' {
      Install-Harness 'hermes' $dest
      Write-Host "Hermes: installed in $dest (type /socratic; start a new session if Hermes is already running)"
    }
    'pi' {
      Install-Harness 'pi' $dest
      Write-Host "Pi: installed in $dest (type /socratic)"
    }
    'copilot' {
      Install-Harness 'copilot' $dest
      Write-Host "GitHub Copilot: installed in $dest and ~\.github\agents (pick the 'socratic' agent, or type /socratic)"
    }
  }
  $installed++
}

if ($installed -eq 0) {
  Fail "No harness found. Name one explicitly: .\install.ps1 [claude|opencode|codex|hermes|pi|copilot]"
}

New-Item -ItemType Directory -Force -Path (Join-Path $HOME 'socratic-journal') | Out-Null
