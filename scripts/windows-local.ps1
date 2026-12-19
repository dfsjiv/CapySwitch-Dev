param(
    [ValidateSet('Build','Verify','Smoke','All')][string]$Task = 'Build',
    [string]$VisualStudioRoot = $env:VSINSTALLDIR
)
# Run via pwsh -NoProfile -File scripts/windows-local.ps1 in a child shell.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root
$build = Join-Path $root '.local-build'
$env:TEMP = Join-Path $build 'tmp'
$env:TMP = $env:TEMP
$env:TMPDIR = $env:TEMP
$env:npm_config_cache = Join-Path $build 'npm-cache'
$env:PLAYWRIGHT_BROWSERS_PATH = Join-Path $build 'browsers'
$env:CARGO_TARGET_DIR = Join-Path $root 'src-tauri\target'
$env:CARGO_HOME = Join-Path $build 'cargo'
$env:CARGO_NET_GIT_FETCH_WITH_CLI = 'true'
$env:CARGO_PROFILE_DEV_DEBUG = '0'
if (!$env:CARGO_BUILD_JOBS) { $env:CARGO_BUILD_JOBS = '6' }
New-Item -ItemType Directory -Path $env:TEMP -Force | Out-Null

function Invoke-CheckedTool([string] $Name, [string[]] $Arguments) {
    & $Name @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Name failed with exit code $LASTEXITCODE" }
}

$version = (Get-Content -LiteralPath package.json -Raw | ConvertFrom-Json).version
$binary = Join-Path $root "release\CapySwitch-$version-x64.exe"
if ($Task -ne 'Smoke') {
    if (!(Get-Command cl.exe -ErrorAction SilentlyContinue)) {
        if (!$VisualStudioRoot) {
            $vswhere = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio\Installer\vswhere.exe'
            if (Test-Path -LiteralPath $vswhere) {
                $VisualStudioRoot = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
            }
        }
        $override = Join-Path $build 'visual-studio-root.txt'
        if (!$VisualStudioRoot -and (Test-Path -LiteralPath $override)) {
            $VisualStudioRoot = (Get-Content -LiteralPath $override -Raw).Trim()
        }
        if (!$VisualStudioRoot) { throw 'Pass -VisualStudioRoot or use a VS x64 developer shell.' }
        $vcBase = Join-Path $VisualStudioRoot 'VC\Tools\MSVC'
        $vc = Get-ChildItem $vcBase -Directory | Where-Object {
            Test-Path -LiteralPath (Join-Path $_.FullName 'bin\Hostx64\x64\cl.exe')
        } | Sort-Object @{Expression={$_.Name -like '14.44.*'};Descending=$true}, @{Expression={[version]$_.Name};Descending=$true} | Select-Object -First 1 -ExpandProperty FullName
        $sdk = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Windows Kits\10'
        $ver = Get-ChildItem "$sdk\Lib" -Directory | Where-Object {
            (Test-Path "$($_.FullName)\um\x64\kernel32.lib") -and (Test-Path "$($_.FullName)\ucrt\x64\ucrt.lib")
        } | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1 -ExpandProperty Name
        if (!$vc -or !$ver) { throw 'Missing MSVC x64 compiler or Windows SDK.' }
        $env:Path = "$vc\bin\Hostx64\x64;$sdk\bin\$ver\x64;$env:Path"
        $env:LIB = "$vc\lib\x64;$sdk\Lib\$ver\ucrt\x64;$sdk\Lib\$ver\um\x64"
        $env:INCLUDE = "$vc\include;$sdk\Include\$ver\ucrt;$sdk\Include\$ver\shared;$sdk\Include\$ver\um;$sdk\Include\$ver\winrt"
        $env:VCINSTALLDIR = Join-Path $VisualStudioRoot 'VC\'
        $env:VSCMD_ARG_TGT_ARCH = 'x64'
        $env:VSCMD_ARG_HOST_ARCH = 'x64'
    }
    $sysroot = rustc --print sysroot
    if (!(Get-Command cargo.exe -ErrorAction SilentlyContinue)) {
        $env:Path = "$sysroot\bin;$env:Path"
    }
    if (!(Test-Path -LiteralPath 'node_modules\.bin\tauri.cmd')) {
        Invoke-CheckedTool npm.cmd @('ci','--no-audit','--no-fund')
    }
}
if ($Task -in 'Verify','All') {
    $rustVersion = ((rustc -V) -split ' ')[1]
    $extra = Join-Path $build "clippy-$rustVersion-x86_64-pc-windows-msvc\clippy-preview\bin"
    if (Test-Path -LiteralPath "$extra\cargo-clippy.exe") {
        $env:Path = "$extra;$sysroot\bin;$env:Path"
        $env:SYSROOT = $sysroot
    }
    Invoke-CheckedTool npm.cmd @('run','verify')
    if (!(Test-Path -LiteralPath "$env:ProgramFiles\Google\Chrome\Application\chrome.exe")) {
        Invoke-CheckedTool '.\node_modules\.bin\playwright.cmd' @('install','chromium')
    }
    Invoke-CheckedTool npm.cmd @('run','test:ui')
}
if ($Task -in 'Build','All') {
    # Keep developer-specific build paths out of panic messages in public releases.
    $paths = @($root, $sysroot, $env:USERPROFILE) | Where-Object { $_ } | ForEach-Object {
        "--remap-path-prefix=$_=/build"
    }
    if (!$env:CARGO_ENCODED_RUSTFLAGS -and $env:RUSTFLAGS) { $env:CARGO_ENCODED_RUSTFLAGS = ($env:RUSTFLAGS -split ' ') -join [char]31 }
    $env:CARGO_ENCODED_RUSTFLAGS = (@($env:CARGO_ENCODED_RUSTFLAGS) + $paths | Where-Object { $_ }) -join [char]31
    Invoke-CheckedTool npm.cmd @('run','pack:win')
    Copy-Item -LiteralPath "$env:CARGO_TARGET_DIR\release\CapySwitch.exe" -Destination $binary
    $digest = (Get-FileHash -LiteralPath $binary -Algorithm SHA256).Hash.ToLowerInvariant()
    Set-Content -LiteralPath "$binary.sha256" -Value "$digest  $(Split-Path -Leaf $binary)" -Encoding ascii
    Write-Output "Built $binary"
}
if ($Task -in 'Smoke','All') {
    $env:APPDATA = Join-Path $build 'smoke\roaming'
    $env:LOCALAPPDATA = Join-Path $build 'smoke\local'
    $env:CODEX_HOME = Join-Path $build 'smoke\codex'
    $env:WEBVIEW2_USER_DATA_FOLDER = Join-Path $build 'smoke\webview'
    $process = Start-Process -FilePath $binary -ArgumentList '--smoke-test' -WindowStyle Hidden -PassThru -Wait
    if ($process.ExitCode -ne 0) { throw "Isolated WebView smoke test failed with exit code $($process.ExitCode)" }
    Write-Output 'Isolated WebView smoke test passed.'
}
