# SPDX-License-Identifier: GPL-2.0-only
# Offline installer for Windows 10/11, Windows PowerShell 5.1 or PowerShell 7.
# All traffic goes to the directly connected wired router. Never store passwords.
[CmdletBinding()]
param(
    [string]$Ethernet = 'Ethernet',
    [string]$Router = '',
    [switch]$AppsOnly,
    [switch]$VerifyOnly,
    [string]$Bundle = $PSScriptRoot
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$firmware = 're-cs-03-nss-r2-apps-factory.bin'
$payload = 'mihomo-linux-arm64-v1.19.34.gz'
$payloadHash = 'daaf78a6240a282cdfd75bcbf98fe321f6bd52765cc29e79f344191198f0b50f'
function Confirm-HouyiFile([string]$Name,[string]$Hash){
    $file = Join-Path $Bundle $Name
    if (!(Test-Path -LiteralPath $file -PathType Leaf) -or
        (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $Hash) {
        throw "Missing or damaged file $Name"
    }
}
$line = (Get-Content -LiteralPath (Join-Path $Bundle "$firmware.sha256") -Raw).Trim()
if ($line -notmatch ('^([0-9a-f]{64})  ' + [regex]::Escape($firmware) + '$')) {
    throw 'Unexpected firmware checksum format'
}
$hash = $Matches[1]
Confirm-HouyiFile $firmware $hash
Confirm-HouyiFile $payload $payloadHash
Write-Host "Firmware and application data verified. SHA256 $hash"
if ($VerifyOnly) { return }
$sshPath = (Get-Command ssh.exe -CommandType Application | Select-Object -First 1).Source
$adapter = Get-NetAdapter -Name $Ethernet -Physical
if (@($adapter).Count -ne 1 -or $adapter.MediaType -ne '802.3') { throw 'Select one physical Ethernet adapter' }
$idx = $adapter.ifIndex

function Assert-HouyiRoute([string]$IP) {
    $ipObject = [Net.IPAddress]::Parse($IP)
    if ($ipObject.AddressFamily -ne 'InterNetwork' -or $ipObject.ToString() -ne $IP -or
        $IP -notmatch '^(192\.168\.|10\.|172\.(1[6-9]|2[0-9]|3[01])\.)') {
        throw 'A private LAN IPv4 address is required'
    }
    $path = @(Find-NetRoute -RemoteIPAddress $IP)
    if ($path.Count -lt 2 -or $path[0].InterfaceIndex -ne $idx -or
        $path[1].InterfaceIndex -ne $idx -or $path[1].NextHop -ne '0.0.0.0') {
        throw "No direct Ethernet route to $IP. Check the adapter and cable."
    }
    return $path[0].IPAddress
}

if (!$AppsOnly) {
    Write-Host 'RE-CS-03 only. Use the original eMMC layout and U-Boot 25.02.06.'
    Write-Host 'Connect WAN in recovery mode. Set Ethernet to 192.168.1.2/24 with no gateway.'
    if ((Read-Host 'Confirm model, original layout and backups by typing RE-CS-03') -cne 'RE-CS-03') { throw 'Cancelled' }
    if ((Assert-HouyiRoute '192.168.1.1') -ne '192.168.1.2') { throw 'Unexpected Ethernet address' }
    $common = @('--noproxy','*','--interface','192.168.1.2','--connect-timeout','5','--http1.1','-fsS')
    $page = (& curl.exe @common --max-time 10 http://192.168.1.1/) -join ' '
    if ($LASTEXITCODE -or $page -notmatch 'Firmware\s+update' -or
        $page -notmatch 'uboot2\.0\s*version:\s*25\.02\.06' -or $page -notmatch 'name\s*=\s*["'']?firmware') {
        throw 'Recovery page does not match the tested U-Boot'
    }
    Push-Location -LiteralPath $Bundle
    try {
        $reply = (& curl.exe @common --max-time 180 -F "firmware=@$firmware;type=application/octet-stream" http://192.168.1.1/) -join ' '
        if ($LASTEXITCODE -or $reply -notmatch 'UPDATE\s+IN\s+PROGRESS') {
            throw 'No upload acknowledgement. Leave power connected. Do not send a second upload.'
        }
    } finally { Pop-Location }
    Write-Host 'Firmware accepted. Leave power connected. Wait for the reboot, then move the cable to LAN1 and restore Ethernet DHCP.'
    [void](Read-Host 'Press Enter when LAN1 is connected and DHCP is ready')
}
if (!$Router) {
    $gw = @(Get-NetRoute -InterfaceIndex $idx -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue)
    if ($gw.Count -eq 1) { $Router = $gw[0].NextHop }
    else { $Router = Read-Host 'Enter the LAN gateway address of your Houyi' }
}
$source = Assert-HouyiRoute $Router
Write-Host "Checking router $Router over $Ethernet. Verify the SSH host key when prompted."
$argsSsh = @('-T','-b',$source,'-o','ConnectTimeout=10','-o','ClearAllForwardings=yes')
if ($env:CODEX_SECRETS_DIR) {
    $known = (Join-Path $env:CODEX_SECRETS_DIR 'houyi-offline-known-hosts').Replace('\','/')
    if ($known -match '[\s"]') { throw 'The SSH known-hosts path cannot contain spaces or quotes.' }
    $argsSsh += @('-o',"UserKnownHostsFile=$known")
}
$argsSsh += "root@$Router"
# Use a single shell argument without double quotes for Windows PowerShell 5.
$check = 'grep -qx jdcloud,re-cs-03 /tmp/sysinfo/board_name && grep -qx r2-06b821c3 /rom/etc/openwrt_version && test -x /rom/usr/sbin/houyi-apps || exit 7; if test -s /etc/openclash/core/clash_meta; then echo PRESERVE; else echo INSTALL; fi'
$status = & $sshPath @argsSsh $check
if ($LASTEXITCODE -ne 0) { throw 'Cannot confirm the installed r2 offline build. Fix SSH or retry with -AppsOnly.' }
if ($status -eq 'PRESERVE') { Write-Host 'Keeping the existing OpenClash core.'; return }
if ($status -ne 'INSTALL') { throw 'Unexpected response from the router' }
# Use a binary stream even on Windows PowerShell, whose pipes transcode files.
$proc = New-Object System.Diagnostics.Process
$proc.StartInfo.FileName = $sshPath
$proc.StartInfo.UseShellExecute = $false
$proc.StartInfo.RedirectStandardInput = $true
$proc.StartInfo.Arguments = ($argsSsh -join ' ') + ' /rom/usr/sbin/houyi-apps install'
$stream = [IO.File]::OpenRead((Resolve-Path -LiteralPath (Join-Path $Bundle $payload)).Path)
try {
    if (!$proc.Start()) { throw 'Failed to start SSH' }
    try { $stream.CopyTo($proc.StandardInput.BaseStream) } finally { $proc.StandardInput.Close() }
    $proc.WaitForExit()
    if ($proc.ExitCode -ne 0) { throw 'Offline installation failed. Check p23 and retry with -AppsOnly.' }
} finally { $stream.Dispose(); $proc.Dispose() }
Write-Host "Installation finished. Open http://$Router/ to configure services."
