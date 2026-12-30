<#
.SYNOPSIS
    Finds the tools the build needs. Dot-source it: . "$PSScriptRoot\..\tools\env.ps1"

.DESCRIPTION
    Sets:
      $TwrJdk     JDK 25+ (TWR_JDK, JAVA_HOME or %USERPROFILE%\tools\jdk-25)
      $TwrPzDir   the game folder (PZ_DIR or Steam's default library)
      $TwrPzJar   projectzomboid.jar
      $TwrZbJar   ZombieBuddy.jar to compile against, $null if not found (ZB_JAR, the Steam Workshop copy of
                 ZombieBuddy 3619862853, Zomboid\mods\ZombieBuddy, or a manual install in the game folder)
      $TwrUserDir the Zomboid user folder (PZ_USER_DIR or %USERPROFILE%\Zomboid)
    and the function Get-TwrJarVersion (Implementation-Version from a jar's manifest).
#>

$TwrJdk = @($env:TWR_JDK, $env:JAVA_HOME, (Join-Path $env:USERPROFILE 'tools\jdk-25')) |
    Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'bin\javac.exe')) } | Select-Object -First 1

$TwrPzDir = if ($env:PZ_DIR) { $env:PZ_DIR } else { 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid' }
$TwrPzJar = Join-Path $TwrPzDir 'projectzomboid.jar'
$TwrUserDir = if ($env:PZ_USER_DIR) { $env:PZ_USER_DIR } else { Join-Path $env:USERPROFILE 'Zomboid' }

# ZombieBuddy's mod.info says javaJarFile=../libs/ZombieBuddy.jar, relative to its 42 folder
$steamApps = Split-Path -Parent (Split-Path -Parent $TwrPzDir)
$TwrZbJar = @(
    $env:ZB_JAR,
    (Join-Path $steamApps 'workshop\content\108600\3619862853\mods\ZombieBuddy\libs\ZombieBuddy.jar'),
    (Join-Path $TwrUserDir 'mods\ZombieBuddy\libs\ZombieBuddy.jar'),
    (Join-Path $TwrPzDir 'ZombieBuddy.jar')
) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1

function Get-TwrJarVersion([string]$jar) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [System.IO.Compression.ZipFile]::OpenRead($jar)
    try {
        $entry = $zip.GetEntry('META-INF/MANIFEST.MF')
        if (-not $entry) { return $null }
        $reader = New-Object System.IO.StreamReader($entry.Open())
        try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
        $m = [regex]::Match($text, '(?m)^Implementation-Version:\s*(\S+)')
        if ($m.Success) { return $m.Groups[1].Value }
        return $null
    } finally { $zip.Dispose() }
}
