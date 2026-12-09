<#
.SYNOPSIS
    Read-only, single-directory HTTP file server — Windows stand-in for `python3 -m http.server`.

.DESCRIPTION
    While following docs/install.md section 4 (Telnet-only U-Boot transfer),
    the router fetches images from the PC with `wget
    http://<PC-IP>:<port>/<file>`. On a Linux PC you would run
    `python3 -m http.server`; on Windows run this script instead.

    Security: only GET requests, only files sitting directly in -RootDir
    (no subdirectories, no path traversal).

.EXAMPLE
    .\houyi-file-server.ps1 -Port 8000 -RootDir .\flash
    # then on the router (Telnet):
    # wget -O /tmp/uboot-640k.bin http://<PC-IP>:8000/uboot-640k.bin
#>
param(
    [int]$Port = 8000,
    [Parameter(Mandatory = $true)][string]$RootDir
)
$ErrorActionPreference = "Stop"
if (-not (Test-Path $RootDir)) { New-Item -ItemType Directory -Path $RootDir -Force | Out-Null }
$enc = [System.Text.Encoding]::ASCII
$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $Port)
$listener.Start()
Write-Host "HTTP file server on :$Port serving $RootDir"
while ($true) {
    $client = $listener.AcceptTcpClient()
    try {
        $stream = $client.GetStream()
        $stream.ReadTimeout = 10000
        $buf = New-Object byte[] 8192
        $req = ""
        while ($true) {
            $n = $stream.Read($buf, 0, $buf.Length)
            if ($n -le 0) { break }
            $req += $enc.GetString($buf, 0, $n)
            if ($req.Contains("`r`n`r`n")) { break }
        }
        $firstLine = ($req -split "`r`n")[0]
        Write-Host "REQ: $firstLine"
        $parts = $firstLine -split ' '
        if ($parts.Length -lt 2) { $client.Close(); continue }
        $path = $parts[1].TrimStart('/')
        $path = [Uri]::UnescapeDataString($path)
        # security: filename only, no traversal
        $safe = Split-Path $path -Leaf
        $file = Join-Path $RootDir $safe
        if (($parts[0] -ne "GET") -or -not (Test-Path $file -PathType Leaf) -or ((Split-Path $path -Parent) -ne "")) {
            $body = $enc.GetBytes("HTTP/1.0 404 Not Found`r`nContent-Length: 9`r`nConnection: close`r`n`r`nNot Found")
            $stream.Write($body, 0, $body.Length)
            Write-Host "RESP: 404 for $path"
        } else {
            $bytes = [System.IO.File]::ReadAllBytes($file)
            $header = "HTTP/1.0 200 OK`r`nContent-Type: application/octet-stream`r`nContent-Length: $($bytes.Length)`r`nConnection: close`r`n`r`n"
            $hb = $enc.GetBytes($header)
            $stream.Write($hb, 0, $hb.Length)
            $stream.Write($bytes, 0, $bytes.Length)
            Write-Host "RESP: 200 $($bytes.Length) bytes -> $safe"
        }
        $stream.Close()
    } catch {
        Write-Host "ERR: $_"
    } finally {
        $client.Close()
    }
}
