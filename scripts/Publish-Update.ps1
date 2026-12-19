#Requires -Version 7.2
# Build, verify, smoke-test and sign locally. Only -Publish writes to GitHub.
[CmdletBinding()]
param([switch]$Publish)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'A Windows x64 release machine is required.' }
$repo = 'dfsjiv/CapySwitch-Dev'
$branch = 'feature/capyswitch-soft-update'
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root
$env:TEMP = Join-Path $root '.local-build/tmp'
[IO.Directory]::CreateDirectory($env:TEMP) | Out-Null
$env:TMP = $env:TEMP
$env:TMPDIR = $env:TEMP
$keyFile = Join-Path $root '.git/capyswitch-signing/release.dpapi'
$public = (Get-Content -Raw -LiteralPath 'src-tauri/src/update-key.b64').Trim()
$version = (Get-Content -Raw -LiteralPath package.json | ConvertFrom-Json).version
if ($version -cnotmatch '\A(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z') { throw 'Choose a stable X.Y.Z version.' }
$tag = "capyswitch-v$version"
$notes = "docs/releases/$tag.md"
if (!(Test-Path -LiteralPath $notes -PathType Leaf)) { throw "Missing release notes: $notes" }
if (!(Test-Path -LiteralPath $keyFile -PathType Leaf)) { throw 'Original signing key required on the release machine.' }
if (!(Get-Content -Raw -LiteralPath 'scripts/Update-CapySwitch.ps1').Contains("'$public'")) { throw 'Installer key does not match the app.' }
$escaped = [regex]::Escape($version)
$lock = Get-Content -LiteralPath 'package-lock.json' -Raw | ConvertFrom-Json -AsHashtable
if (($lock.version -cne $version) -or ($lock.packages[''].version -cne $version) -or
    ((Get-Content -LiteralPath 'src-tauri/tauri.conf.json' -Raw | ConvertFrom-Json).version -cne $version) -or
    ((Get-Content -LiteralPath 'src-tauri/Cargo.toml' -Raw) -cnotmatch ('name = "capyswitch"\r?\nversion = "' + $escaped + '"')) -or
    ((Get-Content -LiteralPath 'src-tauri/Cargo.lock' -Raw) -cnotmatch ('name = "capyswitch"\r?\nversion = "' + $escaped + '"'))) {
    throw 'Check the Cargo, npm and Tauri versions.'
}

function Invoke-ReleaseTool([string]$Tool, [string[]]$Arguments) {
    & $Tool @Arguments
    if ($LASTEXITCODE) { throw "$Tool failed (exit $LASTEXITCODE)" }
}

function Assert-ReleaseTree {
    if ((Invoke-ReleaseTool git @('branch','--show-current')) -cne $branch) { throw "Expected release branch $branch" }
    if (Invoke-ReleaseTool git @('status','--porcelain')) { throw 'Commit reviewed source and release notes before signing.' }
    if ((Invoke-ReleaseTool git @('rev-parse','HEAD')) -cne $commit) { throw 'HEAD changed during the build.' }
    if ((Invoke-ReleaseTool git @('ls-files')) -match '(^|/)(auth\.json|accounts\.json|\.env|[^/]+\.(dpapi|pkcs8|pem|pfx|p12|key|keychain|codingauth|codexauth))$') {
        throw 'Refusing to publish tracked account data or key files.'
    }
}

function Get-ReleaseSignature([byte[]]$Payload) {
    $protected = [IO.File]::ReadAllBytes($keyFile)
    $der = [Security.Cryptography.ProtectedData]::Unprotect(
        $protected, $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
    $rsa = [Security.Cryptography.RSA]::Create()
    try {
        $length = 0
        $rsa.ImportPkcs8PrivateKey($der, [ref]$length)
        $params = $rsa.ExportParameters($false)
        if ($length -ne $der.Length -or [Convert]::ToBase64String($params.Modulus) -cne $public -or
            [Convert]::ToBase64String($params.Exponent) -cne 'AQAB') {
            throw 'The private key does not match the pinned public key.'
        }
        $sha = [Security.Cryptography.HashAlgorithmName]::SHA256
        $pad = [Security.Cryptography.RSASignaturePadding]::Pkcs1
        $signature = $rsa.SignData($Payload, $sha, $pad)
        if (!$rsa.VerifyData($Payload, $signature, $sha, $pad)) { throw 'Signature self-check failed.' }
        return [Convert]::ToBase64String($signature)
    } finally {
        [Array]::Clear($der, 0, $der.Length)
        $rsa.Dispose()
    }
}

$commit = Invoke-ReleaseTool git @('rev-parse','HEAD')
Assert-ReleaseTree
$gitAuth = @('-c','credential.helper=','-c','credential.helper=!gh auth git-credential')
if ($Publish) {
    $remote = Invoke-ReleaseTool git @('remote','get-url','--push','--all','fork')
    if (@($remote).Count -ne 1 -or $remote -cne "https://github.com/$repo.git") { throw 'Unexpected fork push destination.' }
    $destination = Invoke-ReleaseTool gh @('api',"repos/$repo") | ConvertFrom-Json
    if ($destination.full_name -cne $repo -or $destination.private -or !$destination.permissions.push) {
        throw 'Public fork and GitHub write access are required.'
    }
    $published = Invoke-ReleaseTool gh @('release','list','--repo',$repo,'--limit','100','--json','tagName,isDraft,isPrerelease') | ConvertFrom-Json
    foreach ($item in $published) {
        if ($item.tagName -eq $tag) { throw 'This release already exists. Do not replace published assets.' }
        if (!$item.isDraft -and !$item.isPrerelease -and $item.tagName -match '^capyswitch-v(\d+\.\d+\.\d+)$' -and
            [version]$Matches[1] -ge [version]$version) { throw 'This version is not newer than the published channel.' }
    }
    if (Invoke-ReleaseTool git ($gitAuth + @('ls-remote','--tags','fork',"refs/tags/$tag"))) {
        throw 'Remote tag already exists. Choose a new version.'
    }
}

Invoke-ReleaseTool pwsh.exe @('-NoProfile','-File',(Join-Path $PSScriptRoot 'windows-local.ps1'),'-Task','All')
Assert-ReleaseTree
$stage = Join-Path $root "release/channel/$version"
[IO.Directory]::CreateDirectory($stage) | Out-Null
$exe = Join-Path $stage 'CapySwitch.exe'
$installer = Join-Path $stage 'Update-CapySwitch.ps1'
$manifest = Join-Path $stage 'capyswitch-windows-x64.json'
$checksums = Join-Path $stage 'SHA256SUMS.txt'
Copy-Item -LiteralPath "release/CapySwitch-$version-x64.exe" -Destination $exe
Copy-Item -LiteralPath 'scripts/Update-CapySwitch.ps1' -Destination $installer
$info = Get-Item -LiteralPath $exe
if ($info.VersionInfo.ProductName -cne 'CapySwitch' -or $info.VersionInfo.ProductVersion -cne $version -or
    $info.Length -lt 1 -or $info.Length -gt 64MB) { throw 'Unexpected executable or version.' }
$payload = [ordered]@{
    schema = 1
    repository = $repo
    platform = 'windows-x64'
    version = $version
    size = $info.Length
    sha256 = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant()
}
$bytes = [Text.Encoding]::UTF8.GetBytes(($payload | ConvertTo-Json -Compress))
$envelope = [ordered]@{
    payload = [Convert]::ToBase64String($bytes)
    signature = Get-ReleaseSignature $bytes
}
$envelope | ConvertTo-Json -Compress | Set-Content -LiteralPath $manifest -Encoding utf8NoBOM
$proof = Start-Process -FilePath $exe -ArgumentList '--verify-update' -WindowStyle Hidden -PassThru -Wait
if ($proof.ExitCode -ne 0) { throw 'Native release verification failed.' }
$assets = @($exe,$installer,$manifest)
$assets | ForEach-Object {
    $digest = (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant()
    "$digest  $(Split-Path -Leaf $_)"
} | Set-Content -LiteralPath $checksums -Encoding ascii
Write-Host "Verified $tag at $commit. Public assets: $stage"
if (!$Publish) { return }
Assert-ReleaseTree
$refspec = 'refs/heads/{0}:refs/heads/{0}' -f $branch
Invoke-ReleaseTool git ($gitAuth + @('push','-u','fork',$refspec))
# Create a new tag at the tested commit. Only the four named files leave the release directory.
Invoke-ReleaseTool gh (@('release','create',$tag,'--repo',$repo,'--target',$commit,'--latest',
    '--title',"CapySwitch-Dev $version - Windows x64",'--notes-file',$notes) + $assets + @($checksums))
