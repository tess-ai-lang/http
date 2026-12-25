# Tess.Http L2 plugin .tlb build script (tessc 0.6.7+)
#
# Usage (Windows PowerShell 5.1 / PowerShell 7+; other platforms may use pwsh):
#   powershell -File build.ps1 [-SourceDir src/http] [-OutputDir dist] [-Platform win|posix] [-NetTlb ../net/dist/tess.net.0.1.0.tlb]
#
# Builds <OutputDir>/tess.http.<version>.tlb from <SourceDir>/tess.http.tess.
# Because tessc does not support importing one plugin (`import plugin::...`) inside
# another plugin's source, the net source files packed inside the referenced
# tess.net .tlb are unpacked into a staging directory as `src/http/net/*.tess`
# and imported as a regular module (`import "net/tess.net.tess" as net;`).
# The resulting HTTP .tlb is self-contained: hosts only declare `[plugins.tess_http]`.
# Prints the command text of each step before executing it.
# Any failure aborts the build.

param(
    [string]$SourceDir = "src/http",
    [string]$OutputDir = "dist",
    [ValidateSet("win", "posix")]
    [string]$Platform = $(if ($env:OS -eq "Windows_NT") { "win" } else { "posix" }),
    [string]$NetTlb = "../net/dist/tess.net.0.1.0.tlb"
)

function Show-Step([string]$Command) {
    Write-Host "> $Command"
}

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path $PSScriptRoot).Path
if (-not [System.IO.Path]::IsPathRooted($SourceDir)) {
    $SourceDir = Join-Path $RepoRoot $SourceDir
}
if (-not [System.IO.Path]::IsPathRooted($OutputDir)) {
    $OutputDir = Join-Path $RepoRoot $OutputDir
}
if (-not [System.IO.Path]::IsPathRooted($NetTlb)) {
    $NetTlb = Join-Path $RepoRoot $NetTlb
}
$NetTlb = [System.IO.Path]::GetFullPath($NetTlb)

Show-Step "Get-Command tessc -ErrorAction SilentlyContinue"
if ($null -eq (Get-Command tessc -ErrorAction SilentlyContinue)) {
    throw "tessc not found in PATH"
}
Show-Step "Test-Path `"$NetTlb`""
if (-not (Test-Path $NetTlb)) {
    throw "net tlb not found: $NetTlb (build ../net first: ../net/deploy/build.ps1 -Platform $Platform -OutputDir dist; the tlb must be placed where this script can read it)"
}

$Manifest = Join-Path $RepoRoot "tess.toml"
Show-Step "Test-Path `"$Manifest`""
if (-not (Test-Path $Manifest)) {
    throw "manifest not found: $Manifest"
}
Show-Step "Get-Content -Raw -Encoding UTF8 `"$Manifest`""
$ManifestText = Get-Content -Raw -Encoding UTF8 $Manifest
if ($ManifestText -notmatch '(?m)^\s*version\s*=\s*"([^"]+)"\s*$') {
    throw "version not found in [package] section of $Manifest"
}
$Version = $Matches[1]

$RootSource = Join-Path $SourceDir "tess.http.tess"
Show-Step "Test-Path `"$RootSource`""
if (-not (Test-Path $RootSource)) {
    throw "plugin source not found: $RootSource"
}

$Tlb = Join-Path $OutputDir "tess.http.$Version.tlb"
Show-Step "New-Item -ItemType Directory -Path `"$OutputDir`" -Force"
New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

Add-Type -AssemblyName System.IO.Compression.FileSystem

# Validate the net tlb target matches the requested platform.
Show-Step "[System.IO.Compression.ZipFile]::OpenRead(`"$NetTlb`") # read tlb.json target"
$Zip = [System.IO.Compression.ZipFile]::OpenRead($NetTlb)
try {
    $MetaEntry = $Zip.GetEntry("tlb.json")
    if ($null -eq $MetaEntry) {
        throw "net tlb has no tlb.json: $NetTlb"
    }
    $MetaReader = New-Object System.IO.StreamReader($MetaEntry.Open())
    try {
        $Meta = $MetaReader.ReadToEnd() | ConvertFrom-Json
    } finally {
        $MetaReader.Close()
    }
    $Target = [string]$Meta.target
    if ($Platform -eq "win" -and $Target -notmatch "windows") {
        throw "net tlb target '$Target' does not match platform 'win' (rebuild ../net with -Platform win)"
    }
    if ($Platform -eq "posix" -and $Target -notmatch "linux") {
        throw "net tlb target '$Target' does not match platform 'posix' (build ../net with -Platform posix and pass its tlb via -NetTlb)"
    }
} finally {
    $Zip.Dispose()
}

$Stage = Join-Path ([System.IO.Path]::GetTempPath()) ("tess-http-plugin-" + [System.Guid]::NewGuid().ToString("N"))
$StageSrc = Join-Path $Stage "src/http"
$NetStage = Join-Path $StageSrc "net"
Show-Step "New-Item -ItemType Directory -Path `"$NetStage`" -Force"
New-Item -ItemType Directory -Path $NetStage -Force | Out-Null

try {
    # 1. Copy HTTP plugin sources (top-level *.tess only).
    Show-Step "Copy-Item `"$SourceDir/*.tess`" `"$StageSrc`""
    Copy-Item (Join-Path $SourceDir "*.tess") $StageSrc

    # 2. Unpack net sources from the .tlb into staging src/http/net/.
    Show-Step "[System.IO.Compression.ZipFile]::OpenRead(`"$NetTlb`") # extract src/*.tess -> `"$NetStage`""
    $NetCount = 0
    $Zip = [System.IO.Compression.ZipFile]::OpenRead($NetTlb)
    try {
        foreach ($Entry in $Zip.Entries) {
            if ($Entry.FullName.StartsWith("src/") -and $Entry.FullName.EndsWith(".tess")) {
                $DestName = [System.IO.Path]::GetFileName($Entry.FullName)
                $DestPath = Join-Path $NetStage $DestName
                [System.IO.Compression.ZipFileExtensions]::ExtractToFile($Entry, $DestPath, $true)
                $NetCount += 1
            }
        }
    } finally {
        $Zip.Dispose()
    }
    if ($NetCount -eq 0) {
        throw "no net sources (src/*.tess) found inside $NetTlb"
    }

    # 3. POSIX build: swap the package_platform literal in the staged root module.
    if ($Platform -eq "posix") {
        $StagedRoot = Join-Path $StageSrc "tess.http.tess"
        Show-Step "[System.IO.File]::ReadAllText(`"$StagedRoot`").Replace('return `"win-x64`";', 'return `"posix-x64`";')"
        $StagedText = [System.IO.File]::ReadAllText($StagedRoot)
        $StagedText = $StagedText.Replace('return "win-x64";', 'return "posix-x64";')
        [System.IO.File]::WriteAllText($StagedRoot, $StagedText, $Utf8NoBom)
    }

    # 4. Staged manifest: keep [package]/[lib]/[lib.exports]/[build]; drop [plugins.*].
    $StagedManifest = $ManifestText
    $PluginsIdx = $StagedManifest.IndexOf("[plugins.")
    if ($PluginsIdx -ge 0) {
        $StagedManifest = $StagedManifest.Substring(0, $PluginsIdx).TrimEnd() + "`n"
    }
    $StagedManifestPath = Join-Path $Stage "tess.toml"
    Show-Step "[System.IO.File]::WriteAllText(`"$StagedManifestPath`", <manifest without [plugins.*]>, UTF8NoBOM)"
    [System.IO.File]::WriteAllText($StagedManifestPath, $StagedManifest, $Utf8NoBom)

    # 5. Build the standalone .tlb from staging.
    if (Test-Path $Tlb) {
        Show-Step "Remove-Item -Force `"$Tlb`""
        Remove-Item -Force $Tlb
    }
    Show-Step "Push-Location `"$Stage`""
    Push-Location $Stage
    try {
        Show-Step "tessc build --plugin-mode=dynamic -o `"$Tlb`" `"src/http/tess.http.tess`""
        & tessc build --plugin-mode=dynamic -o $Tlb "src/http/tess.http.tess"
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $Tlb)) {
            throw "tessc build --plugin-mode=dynamic failed"
        }
    } finally {
        Show-Step "Pop-Location"
        Pop-Location
    }
} finally {
    if (Test-Path $Stage) {
        Show-Step "Remove-Item -Recurse -Force `"$Stage`""
        Remove-Item -Recurse -Force $Stage
    }
}

Write-Host "Tess.Http L2 plugin .tlb built"
Write-Host "  platform : $Platform"
Write-Host "  version  : $Version"
Write-Host "  net tlb  : $NetTlb ($NetCount source files unpacked)"
Write-Host "  tlb      : $Tlb"
Write-Host "  size     : $((Get-Item $Tlb).Length) bytes"
