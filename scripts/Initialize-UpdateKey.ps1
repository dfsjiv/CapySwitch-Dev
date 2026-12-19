#Requires -Version 7.2
# One-time setup for a NEW channel. Never replace the key of an existing channel.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'Run on the Windows release machine.' }
$root = Split-Path -Parent $PSScriptRoot
$public = Join-Path $root 'src-tauri/src/update-key.b64'
$vault = Join-Path $root '.git/capyswitch-signing'
$key = Join-Path $vault 'release.dpapi'
if (!(Test-Path -LiteralPath "$root/.git" -PathType Container)) { throw 'A regular Git clone is required.' }
if ((Test-Path -LiteralPath $key) -or (Test-Path -LiteralPath $public)) {
    throw 'Key already configured. Keep the original release key and pinned public key.'
}
New-Item -ItemType Directory -Path $vault -Force | Out-Null
$rsa = [System.Security.Cryptography.RSA]::Create(3072)
try {
    $params = $rsa.ExportParameters($false)
    if ([Convert]::ToBase64String($params.Exponent) -cne 'AQAB') { throw 'Unsupported public exponent.' }
    $der = $rsa.ExportPkcs8PrivateKey()
    try {
        $protected = [System.Security.Cryptography.ProtectedData]::Protect(
            $der, $null, [System.Security.Cryptography.DataProtectionScope]::CurrentUser)
        $stream = [IO.File]::Open($key, 'CreateNew', 'Write', 'None')
        try { $stream.Write($protected) } finally { $stream.Dispose() }
    } finally { [Array]::Clear($der, 0, $der.Length) }
    [IO.File]::WriteAllText($public, [Convert]::ToBase64String($params.Modulus) + [Environment]::NewLine, [Text.Encoding]::ASCII)
    Write-Output 'Public modulus created. Keep the DPAPI-protected release key with this Windows profile.'
} finally { $rsa.Dispose() }
