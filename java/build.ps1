<#
.SYNOPSIS
    Builds the mod's Java part: java\build\ThoseWhoRemain.jar, then checks its patches against the installed game.

.DESCRIPTION
    Compiled against ZombieBuddy 2.x (the stable Steam release, 2.3.4) and the installed projectzomboid.jar;
    neither is packed into the jar. A jar built against the 2.x API, without Accessor, also loads on
    ZombieBuddy 3.x (its ZB2Compat rewrites @Patch). So the build refuses a 3.x ZombieBuddy.jar.

    After the build, thosewhoremain.PatchAudit (the same check the mod runs at start) verifies every @Patch:
      - the target class and method exist in this game build;
      - PZ_Optimization (if installed) has not edited that method: its mod-compat scan would switch off its
        own optimization there (pzopt\override-methods.properties).
    A failed check fails the build.

    Paths: tools\env.ps1 (TWR_JDK / JAVA_HOME, PZ_DIR, ZB_JAR).
#>
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
. (Join-Path $root '..\tools\env.ps1')

if (-not $TwrJdk) { throw 'JDK 25+ not found: set TWR_JDK or JAVA_HOME' }
if (-not (Test-Path -LiteralPath $TwrPzJar)) { throw "Game not found: $TwrPzJar (set PZ_DIR)" }
if (-not $TwrZbJar) {
    throw 'ZombieBuddy.jar not found. Subscribe to ZombieBuddy in Steam (Workshop 3619862853) or set ZB_JAR.'
}
$zbVersion = Get-TwrJarVersion $TwrZbJar
if ($zbVersion -and -not $zbVersion.StartsWith('2.')) {
    throw "ZombieBuddy $zbVersion at ${TwrZbJar}: build against 2.x (2.3.4), see the header of this script"
}
Write-Host "ZombieBuddy $zbVersion ($TwrZbJar)"

$modInfo = Join-Path $root '..\mod\42\mod.info'
$version = (Select-String -LiteralPath $modInfo -Pattern '^modversion=(.+)$').Matches[0].Groups[1].Value.Trim()

$out = Join-Path $root 'build'
$classes = Join-Path $out 'classes'
if (Test-Path -LiteralPath $out) { Remove-Item -Recurse -Force -LiteralPath $out }
New-Item -ItemType Directory -Force -Path $classes | Out-Null

$cp = "$TwrPzJar;$TwrZbJar"
$sources = @(Get-ChildItem -LiteralPath (Join-Path $root 'src') -Recurse -Filter *.java | ForEach-Object { $_.FullName })
# --release 25: the game's Java. -proc:none: no annotation processors from the classpath.
& (Join-Path $TwrJdk 'bin\javac.exe') --release 25 -encoding UTF-8 -proc:none -Xlint:all -Werror -cp $cp -d $classes @sources
if ($LASTEXITCODE -ne 0) { throw 'javac failed' }

$manifest = Join-Path $out 'MANIFEST.MF'
Set-Content -LiteralPath $manifest -Encoding ascii -Value "Implementation-Title: Those Who Remain`r`nImplementation-Version: $version`r`n"
$jar = Join-Path $out 'ThoseWhoRemain.jar'
& (Join-Path $TwrJdk 'bin\jar.exe') --create --file $jar --manifest $manifest -C $classes .
if ($LASTEXITCODE -ne 0) { throw 'jar failed' }
Remove-Item -Recurse -Force -LiteralPath $classes, $manifest

# Without pzopt in the game folder, check against the local snapshot of its list (references\pzopt, not in git).
$pzoptList = Join-Path $PSScriptRoot '..\references\pzopt\override-methods.properties'
$auditArgs = @($TwrPzDir)
if (Test-Path -LiteralPath $pzoptList) { $auditArgs += (Resolve-Path -LiteralPath $pzoptList).Path }
& (Join-Path $TwrJdk 'bin\java.exe') -cp "$cp;$jar" thosewhoremain.PatchAudit @auditArgs
if ($LASTEXITCODE -ne 0) { throw 'Patch check failed: do not ship this build' }
Write-Host "Built $jar ($version)"
