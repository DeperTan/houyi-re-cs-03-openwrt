<#
.SYNOPSIS
    TCP receiver for the router backup stream — Windows stand-in for `nc -l`.

.DESCRIPTION
    While following docs/recovery.md (Telnet-only backup), the router streams
    the eMMC backup with `dd | gzip | nc <PC-IP> <port>`. On a Linux PC you
    would run `nc -l -p <port> > out.img.gz`; on Windows run this script
    instead, then trigger the router command. The listener stops after 30 s
    of silence once data has started flowing.

.EXAMPLE
    .\houyi-backup-receiver.ps1 -ListenPort 9000 -OutFile .\emmc-head.img.gz
    # then on the router (Telnet):
    # dd if=/dev/mmcblk0 bs=512 count=566818 | gzip -c | nc <PC-IP> 9000
#>
param(
    [int]$ListenPort = 9000,
    [string]$OutFile = "./emmc-head.img.gz"
)
$ErrorActionPreference = "Stop"
$dir = Split-Path $OutFile -Parent
if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $ListenPort)
$listener.Start()
Write-Host "Listening on :$ListenPort, waiting for connection..."
$client = $listener.AcceptTcpClient()
Write-Host "Connected from $($client.Client.RemoteEndPoint)"
$stream = $client.GetStream()
$fs = [System.IO.File]::Create($OutFile)
$buf = New-Object byte[] (1024*1024)
$total = 0
$last = [DateTime]::UtcNow
try {
    while ($true) {
        if (-not $stream.DataAvailable) {
            if (([DateTime]::UtcNow - $last).TotalSeconds -gt 30 -and $total -gt 0) { break }  # idle timeout after data flow
            Start-Sleep -Milliseconds 50
            continue
        }
        $n = $stream.Read($buf, 0, $buf.Length)
        if ($n -le 0) { break }
        $fs.Write($buf, 0, $n)
        $total += $n
        $last = [DateTime]::UtcNow
    }
} finally {
    $fs.Close(); $fs.Dispose()
    $client.Close(); $listener.Stop()
}
Write-Host "DONE: $total bytes -> $OutFile"
