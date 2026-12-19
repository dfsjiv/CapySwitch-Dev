#Requires -Version 5.1
# Portable Windows x64 installer and repair tool. No GitHub login is required.
# An installed CapySwitch-Dev also checks the same channel on every launch.
[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $PSScriptRoot 'CapySwitch-Portable'),
    [switch]$NoLaunch,
    [switch]$CheckOnly
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ([Environment]::OSVersion.Platform -ne 'Win32NT' -or ![Environment]::Is64BitOperatingSystem) {
    throw 'Windows x64 is required.'
}
Add-Type -AssemblyName System.Net.Http
$repository = 'dfsjiv/CapySwitch-Dev'
$base = "https://github.com/$repository/releases"
$publicModulus = '650JqZG+6PIU+h4skCBpO5PCYgHDoobBQQHJ5WunSR9ud9mAHJS7+OFyNlWY18kHbpVN2rckJ8CbXL2WNtcZoPWErImtYVdcnMQp9a0FVVuRaSGD3LF5YNGIriDqzW49AztGrSjT7T28KUO7B2jMdW6GhIStGpeBcDXl18qwDlj4v3h1eGPRqpQcmf7qY7tn0FX1zLxguxQ2gFEvHeqIVudZ5oD5VuDW4pRneblAjSVrO7s757XuhA6mxl61XpSDqrHMzsfXxcZHbGFHhR6nA1vCUNbmrqSngTnfYi/c73Tlw85SCwq7Nnac1jWnzr5DzKMXL4ZNY/WNAoqCUwN5NBQh1fD3grEMcIBCppwkYnWWSQivACpHXFBXAE4NBucKwYjSyYxdy6z2k262QNhS73v5XxASVaL9xJJkLHz3BeE5DKf1cJmaDDnmK7w4H2lnFjlo1crziu4V7XsjUVovHw9Jas9aWutM+0SjbN4PPdsAAA2imZfsUmse+6EhsJQR'
$manifestName = 'capyswitch-windows-x64.json'
$utf8 = [Text.Encoding]::UTF8

function Get-CapyReleaseBytes([Uri]$Address, [int]$Limit, [int]$Timeout) {
    $handler = [Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect = $false
    $handler.UseCookies = $false
    $handler.UseDefaultCredentials = $false
    $client = [Net.Http.HttpClient]::new($handler)
    try {
        $client.Timeout = [TimeSpan]::FromSeconds($Timeout)
        $client.MaxResponseContentBufferSize = $Limit
        $client.DefaultRequestHeaders.UserAgent.ParseAdd('CapySwitch-Dev')
        $client.DefaultRequestHeaders.Add('Cache-Control','no-cache')
        for ($n = 0; $n -lt 6; $n++) {
            if ($Address.Scheme -ne 'https' -or $Address.Port -ne 443 -or $Address.UserInfo -or
                $Address.Host -notin 'github.com','release-assets.githubusercontent.com','objects.githubusercontent.com') {
                throw 'Unexpected download host.'
            }
            $response = $client.GetAsync($Address).GetAwaiter().GetResult()
            try {
                if ([int]$response.StatusCode -in 301,302,303,307,308) {
                    if (!$response.Headers.Location) { throw 'Redirect has no destination.' }
                    $Address = [Uri]::new($Address, $response.Headers.Location)
                    continue
                }
                if ([int]$response.StatusCode -ne 200) { throw "GitHub returned HTTP $([int]$response.StatusCode)." }
                $bytes = $response.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
                if (!$bytes.Length -or $bytes.Length -gt $Limit) { throw 'Unexpected response size.' }
                return ,$bytes
            } finally { $response.Dispose() }
        }
        throw 'Too many redirects.'
    } finally { $client.Dispose() }
}

function Read-CapyManifest([byte[]]$Bytes) {
    $envelope = $utf8.GetString($Bytes) | ConvertFrom-Json
    $body = [Convert]::FromBase64String($envelope.payload)
    $signature = [Convert]::FromBase64String($envelope.signature)
    $rsa = [Security.Cryptography.RSA]::Create()
    try {
        $key = New-Object Security.Cryptography.RSAParameters
        $key.Modulus = [Convert]::FromBase64String($publicModulus)
        $key.Exponent = [byte[]]@(1,0,1)
        $rsa.ImportParameters($key)
        if (!$rsa.VerifyData($body, $signature, [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)) {
            throw 'Release signature validation failed.'
        }
    } finally { $rsa.Dispose() }
    $release = $utf8.GetString($body) | ConvertFrom-Json
    if ($release.schema -ne 1 -or $release.repository -cne $repository -or $release.platform -cne 'windows-x64' -or
        $release.version -cnotmatch '\A(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z' -or
        $release.sha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $release.size -lt 1 -or $release.size -gt 64MB) {
        throw 'Invalid Windows x64 release metadata.'
    }
    return $release
}

function Assert-CapyFile([string]$Path, $Release) {
    if ((Get-Item -LiteralPath $Path).Length -ne $Release.size -or
        (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $Release.sha256) {
        throw 'Downloaded file size or digest does not match the signed release.'
    }
}

function Test-CapyImage([string]$Path, $Release) {
    $readLock = [IO.File]::Open($Path, 'Open', 'Read', 'Read')
    try {
        Assert-CapyFile $Path $Release
        $probe = Start-Process -FilePath $Path -ArgumentList '--capyswitch-update-probe',$Release.version -PassThru -WindowStyle Hidden
        if (!$probe.WaitForExit(15000)) {
            $probe.Kill()
            $probe.WaitForExit()
            throw 'New version did not respond.'
        }
        if ($probe.ExitCode -ne 42) { throw 'New executable failed the version probe.' }
    } finally { $readLock.Dispose() }
}

if ($PSVersionTable.PSEdition -eq 'Desktop') {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}
Write-Host "Checking $repository ..."
$release = Read-CapyManifest (Get-CapyReleaseBytes "$base/latest/download/$manifestName" 16384 15)
$version = $release.version
if ($CheckOnly) { return $release }
$folder = [IO.Path]::GetFullPath($InstallDir)
[IO.Directory]::CreateDirectory($folder) | Out-Null
if ((Get-Item -LiteralPath $folder).Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw 'Choose a directory without a reparse point.'
}
$target = Join-Path $folder 'CapySwitch.exe'
$id = [guid]::NewGuid().ToString('N')
$tmp = Join-Path $folder ".capyswitch-$id.tmp"
$backup = Join-Path $folder ".capyswitch-$id.previous"
try {
    $guard = [IO.File]::Open("$target.capyswitch-lock", 'OpenOrCreate', 'ReadWrite', 'None')
} catch {
    throw 'Exit CapySwitch from the tray first and check directory permissions.'
}
$created = $false
try {
    $existing = Test-Path -LiteralPath $target -PathType Leaf
    $current = $false
    if ($existing) {
        $entry = Get-Item -LiteralPath $target
        if (($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $entry.VersionInfo.ProductName -ne 'CapySwitch') {
            throw 'Unexpected existing file. Choose a new portable directory.'
        }
        $old = $entry.VersionInfo.ProductVersion
        if ($old -notmatch '^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$') { throw 'Unknown existing version.' }
        $previous = [version]($old.Split('-')[0])
        if ($previous -gt [version]$version) { throw 'Refusing a downgrade.' }
        if ($old -eq $version) {
            Assert-CapyFile $target $release
            $current = $true
        }
    }
    if (!$current) {
        Write-Host "Downloading CapySwitch $version ..."
        $bytes = Get-CapyReleaseBytes "$base/download/capyswitch-v$version/CapySwitch.exe" $release.size 120
        $out = [IO.File]::Open($tmp, 'CreateNew', 'Write', 'None')
        $created = $true
        try {
            $out.Write($bytes, 0, $bytes.Length)
            $out.Flush($true)
        } finally { $out.Dispose() }
        Assert-CapyFile $tmp $release
        try {
            if ($existing) { [IO.File]::Replace($tmp, $target, $backup) }
            else { [IO.File]::Move($tmp, $target) }
            Test-CapyImage $target $release
        } catch {
            if ([IO.File]::Exists($backup)) {
                if ([IO.File]::Exists($target)) { [IO.File]::Replace($backup, $target, $null) }
                else { [IO.File]::Move($backup, $target) }
            } elseif (!$existing -and ![IO.File]::Exists($tmp) -and [IO.File]::Exists($target)) {
                [IO.File]::Move($target, $tmp)
            }
            throw
        }
        if ($existing) { Write-Host "Previous executable: $backup" }
    }
    Write-Host "Verified CapySwitch $version at $target"
} finally {
    if ($created -and [IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
    $guard.Dispose()
}
if (!$NoLaunch) {
    $readLock = [IO.File]::Open($target, 'Open', 'Read', 'Read')
    try {
        Assert-CapyFile $target $release
        Start-Process -FilePath $target -ArgumentList '--skip-update' -WorkingDirectory $folder
    } finally { $readLock.Dispose() }
}
