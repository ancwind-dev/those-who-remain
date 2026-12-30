<#
.SYNOPSIS
    Builds Those Who Remain, runs the offline checks and copies the mod into %USERPROFILE%\Zomboid\mods\ThoseWhoRemain.
.DESCRIPTION
    Only that one folder is written, and it is made equal to mod\ plus the jar. Refuses while the game is running: it
    holds the jar open.
#>
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
. (Join-Path $root 'tools\env.ps1')

if (Get-Process -Name 'ProjectZomboid64' -ErrorAction SilentlyContinue) { throw 'The game is running: close it first, nothing was copied' }
& (Join-Path $root 'java\build.ps1')
& (Join-Path $root 'java\check.ps1')

$src = Join-Path $root 'mod'
$dest = Join-Path $TwrUserDir 'mods\ThoseWhoRemain'
New-Item -ItemType Directory -Force -Path $dest | Out-Null
robocopy $src $dest /MIR /NJH /NJS /NFL /NDL /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE): $src -> $dest" }
$global:LASTEXITCODE = 0
$jarDir = Join-Path $dest '42\media\java\client'
New-Item -ItemType Directory -Force -Path $jarDir | Out-Null
Copy-Item -Force -LiteralPath (Join-Path $root 'java\build\ThoseWhoRemain.jar') -Destination $jarDir
Write-Host "Copied to $dest"
