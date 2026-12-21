# SPDX-License-Identifier: GPL-2.0-only
# Before U-Boot, connect LAN directly to the running OpenWrt router.
# Windows PowerShell 5.1 or PowerShell 7. No flash, reboot or network changes.
[CmdletBinding()]
param(
    [string]$Ethernet = 'Ethernet',
    [string]$Router = '192.168.69.1',
    [string]$Bundle = $PSScriptRoot,
    [string]$Identity = '',
    [switch]$VerifyOnly
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$tar = Get-Item -LiteralPath (Join-Path $Bundle 'r3-apps.tar')
$receiver = Get-Item -LiteralPath (Join-Path $PSScriptRoot 'stage-r3-device.sh')
$line = Get-Content -LiteralPath (Join-Path $Bundle 'r3-apps.tar.sha256') -Raw
if ($line -cnotmatch '\A([a-f0-9]{64})  r3-apps\.tar(\r?\n)?\z') { throw 'Invalid r3-apps.tar.sha256' }
$digest = $Matches[1]
if ($tar.Length -le 0 -or (Get-FileHash -LiteralPath $tar.FullName -Algorithm SHA256).Hash -ne $digest) {
    throw 'Missing or damaged r3-apps.tar'
}
if ($receiver.Length -le 0 -or $receiver.Length -gt 65536 -or
    (Get-Content -LiteralPath $receiver.FullName -Raw).Contains("`r")) {
    throw 'Invalid stage-r3-device.sh. Extract the original file with LF line endings.'
}
$receiverDigest = (Get-FileHash -LiteralPath $receiver.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Host "Offline archive verified. SHA256 $digest"
if ($VerifyOnly) { return }

$address = [Net.IPAddress]::Parse($Router)
if ($address.AddressFamily -ne 'InterNetwork' -or $address.ToString() -ne $Router -or
    $Router -notmatch '^(192\.168\.|10\.|172\.(1[6-9]|2[0-9]|3[01])\.)') {
    throw 'Specify the private LAN IPv4 address of the running OpenWrt router.'
}
$nic = @(Get-NetAdapter -Name $Ethernet -Physical)
if ($nic.Count -ne 1 -or $nic[0].MediaType -ne '802.3' -or $nic[0].Status -ne 'Up') {
    throw 'Select one connected physical Ethernet adapter.'
}
$route = @(Find-NetRoute -RemoteIPAddress $Router)
if ($route.Count -ne 2 -or $route[0].InterfaceIndex -ne $nic[0].ifIndex -or
    $route[1].InterfaceIndex -ne $nic[0].ifIndex -or $route[1].NextHop -ne '0.0.0.0') {
    throw 'No direct route to the router on the selected Ethernet adapter.'
}
$ssh = (Get-Command ssh.exe -CommandType Application | Select-Object -First 1).Source
if (!$env:CODEX_SECRETS_DIR -or !(Test-Path -LiteralPath $env:CODEX_SECRETS_DIR -PathType Container)) {
    throw 'Set CODEX_SECRETS_DIR to a private directory for the SSH known-hosts file.'
}
$root = (Get-Item -LiteralPath $env:CODEX_SECRETS_DIR).FullName.Replace('\','/')
if ($root -match '[\s"%$]') { throw 'Use an SSH secrets path without whitespace, quotes, % or $.' }
$key = 'none'
if ($Identity) {
    if ($Identity -cnotmatch '^[A-Za-z0-9_-][A-Za-z0-9._-]*$' -or
        !(Test-Path -LiteralPath "$root/$Identity" -PathType Leaf)) {
        throw 'Use a key filename in CODEX_SECRETS_DIR.'
    }
    $key = "$root/$Identity"
}
$options = @('-F','none','-T','-b',$route[0].IPAddress,'-o','ConnectTimeout=10',
    '-o','ClearAllForwardings=yes','-o','IdentityAgent=none','-o','IdentitiesOnly=yes',
    '-o',"IdentityFile=$key",'-o','GlobalKnownHostsFile=none','-o','StrictHostKeyChecking=ask',
    '-o',"UserKnownHostsFile=$root/houyi-offline-known-hosts","root@$Router")
# One binary stream. Byte-sized reads avoid buffered read-ahead into the tar.
# The remote command contains no double quotes so .NET Framework can pass it intact.
$remote = 'set -eu; umask 077; f=$(mktemp /tmp/houyi-stage.XXXXXX); trap ''rm -f $f'' EXIT; ' +
          ('dd bs=1 count={0} >$f 2>/dev/null; printf ''{1}  %s\n'' $f | sha256sum -c - >/dev/null; sh $f {2} {3}' -f
            $receiver.Length, $receiverDigest, $digest, $tar.Length)
Write-Host "Staging on $Router over $Ethernet. Verify the SSH host fingerprint if prompted."
$process = New-Object System.Diagnostics.Process
$process.StartInfo.FileName = $ssh
$process.StartInfo.UseShellExecute = $false
$process.StartInfo.RedirectStandardInput = $true
$process.StartInfo.Arguments = ($options -join ' ') + ' "' + $remote + '"'
try {
    if (!$process.Start()) { throw 'Failed to start SSH.' }
    try {
        foreach ($item in @($receiver, $tar)) {
            $stream = [IO.File]::OpenRead($item.FullName)
            try { $stream.CopyTo($process.StandardInput.BaseStream) } finally { $stream.Dispose() }
        }
    } finally {
        $process.StandardInput.Close()
        $process.WaitForExit()
    }
    if ($process.ExitCode -ne 0) { throw 'Staging failed. Do not enter U-Boot yet.' }
} finally { $process.Dispose() }
Write-Host 'Staging complete. Proceed to U-Boot. Keep the overlay intact when flashing r3.'
