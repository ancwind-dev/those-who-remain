<#
.SYNOPSIS
    Checks what can be checked without starting the game: our patches, applied by ZombieBuddy's own engine to the real
    game classes; the Lua: does it compile, and does it do what it should in a fake world; the file with the NPCs.
    The patches run once on the stock classes and, if PZ_Optimization is installed, once more
    behind its own agent, first in line as in the game.
    Needs java\build\ThoseWhoRemain.jar (java\build.ps1). The game is not started and nothing is written outside java\build.
.PARAMETER Dump
    Keep the patched classes in java\build\patched for javap.
#>
param([switch]$Dump)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
. (Join-Path $root '..\tools\env.ps1')
$jar = Join-Path $root 'build\ThoseWhoRemain.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw "No $jar : run java\build.ps1 first" }
$out = Join-Path $root 'build\test'
New-Item -ItemType Directory -Force $out | Out-Null
& "$TwrJdk\bin\javac.exe" --release 25 -encoding UTF-8 -proc:none -d $out (Join-Path $root 'test\PatchRun.java')
if ($LASTEXITCODE) { throw 'javac failed' }
$manifest = Join-Path $out 'manifest.txt'
[IO.File]::WriteAllText($manifest, "Premain-Class: PatchRun`nCan-Retransform-Classes: true`nCan-Redefine-Classes: true`n")
$agent = Join-Path $out 'agent.jar'
& "$TwrJdk\bin\jar.exe" cfm $agent $manifest -C $out PatchRun.class -C $out 'PatchRun$1.class'
if ($LASTEXITCODE) { throw 'jar failed' }
$runs = [ordered]@{ 'stock' = $null }
$pzopt = Join-Path $TwrPzDir 'pzopt\agent\pzopt-agent.jar'
if (Test-Path -LiteralPath $pzopt) { $runs['PZ_Optimization'] = $pzopt }
$userDir = Join-Path $out 'home'   # the agent writes its log to the user's folder: not the real one
New-Item -ItemType Directory -Force (Join-Path $userDir 'Zomboid') | Out-Null
$jobs = foreach ($name in $runs.Keys) {
    $jvm = @("-Duser.home=$userDir")
    $cp = "$TwrPzJar;$TwrZbJar;$jar;$agent"
    if ($runs[$name]) { $jvm += @('-Dpzopt.expected=true', "-javaagent:$($runs[$name])"); $cp = "$TwrPzDir;$cp" }
    $jvm += "-javaagent:$agent"
    $extra = @()
    if ($Dump) {
        $d = Join-Path $root "build\patched\$name"
        New-Item -ItemType Directory -Force $d | Out-Null
        $extra = @($d)
    }
    $log = Join-Path $out "$name.log"
    $argLine = (@($jvm + @('-cp', $cp, 'PatchRun') + $extra) | ForEach-Object { '"' + $_ + '"' }) -join ' '
    $p = Start-Process "$TwrJdk\bin\java.exe" -ArgumentList $argLine -WorkingDirectory $TwrPzDir -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $p.Handle   # keeps ExitCode readable
    [pscustomobject]@{ Name = $name; Process = $p; Log = $log }
}

# The rest does not depend on these, nor on one another, and runs at the same time: the file with the NPCs, the Lua compiled by the
# game's own compiler, and the Lua run in the game's own engine against a fake world (java\test\world.lua, body.lua)
& "$TwrJdk\bin\javac.exe" --release 25 -encoding UTF-8 -proc:none -cp "$jar;$TwrPzJar" -d $out (Join-Path $root 'test\StoreRun.java') (Join-Path $root 'test\SurveyRun.java')
if ($LASTEXITCODE) { throw 'javac failed' }
$media = Join-Path $root '..\mod\42\media\lua'
$lua = Join-Path $media 'client\ThoseWhoRemain'
$texts = @('EN', 'RU' | ForEach-Object { Join-Path $media "shared\Translate\$_\IG_UI.json" })
$files = $texts + @((Join-Path $root 'test\world.lua')) + @('Core', 'Journal', 'Windows', 'Arms', 'Guns', 'Stage', 'Wardrobe', 'Look', 'Save', 'Senses', 'Memory', 'Wounds', 'Fight', 'Shelter', 'Loot', 'Clear', 'Siren', 'Remains', 'Head', 'Will', 'People', 'Quiet', 'SelfTest', 'Scene', 'Eyes', 'Sweep', 'Rummage', 'Fallen', 'Zombies', 'Bench', 'Lineup', 'Checks', 'Watch', 'Seen', 'DebugWindow', 'DebugMenu' | ForEach-Object { Join-Path $lua "$_.lua" }) + @((Join-Path $root 'test\body.lua'))
$parts = [ordered]@{
    'store'   = @('--enable-native-access=ALL-UNNAMED', '-cp', "$jar;$TwrPzJar;$out", 'thosewhoremain.StoreRun')
    'survey'  = @('-cp', "$jar;$TwrPzJar;$out", 'thosewhoremain.SurveyRun')
    'compile' = @('-cp', $TwrPzJar, (Join-Path $root '..\tools\LuaCheck.java'), $media, (Join-Path $root '..\tools\lua-globals.txt'))
    'names'   = @('-cp', $TwrPzJar, (Join-Path $root 'test\NamesRun.java'), $TwrPzDir, (Join-Path $lua 'Wardrobe.lua'), (Join-Path $root '..\mod\42\media\sandbox-options.txt'))
    'lua'     = @('-cp', $TwrPzJar, (Join-Path $root 'test\LuaRun.java')) + $files
}
$jobs = @($jobs) + @(foreach ($name in $parts.Keys) {
    $log = Join-Path $out "$name.log"
    $argLine = ($parts[$name] | ForEach-Object { '"' + $_ + '"' }) -join ' '
    $p = Start-Process "$TwrJdk\bin\java.exe" -ArgumentList $argLine -WorkingDirectory $TwrPzDir -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $p.Handle
    [pscustomobject]@{ Name = $name; Process = $p; Log = $log }
})
$failed = 0
foreach ($j in $jobs) {
    $j.Process.WaitForExit()
    Write-Host "== $($j.Name)"
    Get-Content -LiteralPath $j.Log | Where-Object { $parts.Contains($j.Name) -or $_ -match '^  ' } | Write-Host
    if ($j.Process.ExitCode) {
        $failed++
        Get-Content -LiteralPath "$($j.Log).err" | Select-Object -First 30 | Write-Host
    }
}
if ($failed) { throw "$failed test(s) failed, logs in $out" }
