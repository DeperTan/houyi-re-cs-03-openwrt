<#
.SYNOPSIS
    Minimal Telnet client for the JDCloud Houyi RE-CS-03 stock firmware root shell.

.DESCRIPTION
    Windows ships no Telnet client, and PuTTY hides the raw output needed while
    flashing. This script speaks the bare minimum of the Telnet protocol
    (IAC option negotiation), logs in as root, runs the given commands one by
    one, and prints their output with an exit-code marker per command.

    Use only on a device you own. The password is the stock admin password.
    See docs/install.md section 2 for how to open the Telnet service first.

.EXAMPLE
    .\houyi-telnet.ps1 -Password '<admin-password>' -Commands 'uname -a'

.EXAMPLE
    .\houyi-telnet.ps1 -RouterIP 192.168.68.1 -Password '<admin-password>' -Commands 'cat /proc/partitions','block info'
#>
param(
    [string]$RouterIP = "192.168.68.1",
    [string]$User = "root",
    [Parameter(Mandatory = $true)][string]$Password,
    [Parameter(Mandatory = $true)][string[]]$Commands,
    [int]$Port = 23,
    [int]$StepTimeoutSec = 20
)

$ErrorActionPreference = "Stop"
$client = New-Object System.Net.Sockets.TcpClient
$client.ReceiveTimeout = 1000
$client.SendTimeout = 30000
$client.Connect($RouterIP, $Port)
$stream = $client.GetStream()
$enc = [System.Text.Encoding]::ASCII
$sbAll = New-Object System.Text.StringBuilder

function Send-Raw([byte[]]$bytes) {
    $stream.Write($bytes, 0, $bytes.Length)
    $stream.Flush()
}

function Send-Line([string]$text) {
    $bytes = $enc.GetBytes($text + "`r`n")
    Send-Raw $bytes
    Write-Verbose ">> $text"
}

# Byte-level IAC-aware reader; returns $true when new text arrived
$script:iacState = 0
$script:iacCmd = 0
function Read-Chunk([System.Text.StringBuilder]$out) {
    if (-not $stream.DataAvailable) { return $false }
    $buf = New-Object byte[] 4096
    $n = $stream.Read($buf, 0, $buf.Length)
    if ($n -le 0) { return $false }
    for ($i = 0; $i -lt $n; $i++) {
        $b = $buf[$i]
        switch ($script:iacState) {
            0 {
                if ($b -eq 255) { $script:iacState = 1 }
                elseif ($b -eq 0) { }        # CR NUL
                else { [void]$out.Append([char]$b) }
            }
            1 {
                if ($b -eq 255) { [void]$out.Append([char]255); $script:iacState = 0 }
                elseif ($b -ge 251 -and $b -le 254) { $script:iacCmd = $b; $script:iacState = 2 }
                elseif ($b -eq 250) { $script:iacState = 3 }   # SB
                else { $script:iacState = 0 }
            }
            2 {
                # refuse every option -> keep server in char mode basics
                if ($script:iacCmd -eq 251 -or $script:iacCmd -eq 252) {
                    Send-Raw ([byte[]](255,254,$b))   # IAC DONT opt
                } elseif ($script:iacCmd -eq 253 -or $script:iacCmd -eq 254) {
                    Send-Raw ([byte[]](255,252,$b))   # IAC WONT opt
                }
                $script:iacState = 0
            }
            3 { if ($b -eq 255) { $script:iacState = 4 } elseif ($b -eq 240) { $script:iacState = 0 } }
            4 { if ($b -eq 240) { $script:iacState = 0 } else { $script:iacState = 3 } }
        }
    }
    return $true
}

function Wait-Match([System.Text.StringBuilder]$acc, [string]$pattern, [int]$timeoutSec, [string]$label) {
    $rx = [regex]$pattern
    $deadline = [DateTime]::UtcNow.AddSeconds($timeoutSec)
    while ([DateTime]::UtcNow -lt $deadline) {
        [void](Read-Chunk $acc)
        $text = $acc.ToString()
        $m = $rx.Match($text)
        if ($m.Success) { return $m }
        Start-Sleep -Milliseconds 100
    }
    throw "TIMEOUT waiting for '$label' (pattern: $pattern). Buffer tail: [$($acc.ToString().Substring([Math]::Max(0,$acc.Length-200)))]"
}

try {
    Write-Host "=== Connecting & logging in ==="
    $acc = New-Object System.Text.StringBuilder
    [void](Wait-Match $acc "login[:：]\s*$" $StepTimeoutSec "login prompt")
    Send-Line $User
    [void](Wait-Match $acc "assword[:：]" $StepTimeoutSec "password prompt")
    Start-Sleep -Milliseconds 200
    Send-Line $Password
    # wait for shell prompt
    [void](Wait-Match $acc '[#$]\s*$' $StepTimeoutSec "shell prompt")
    Write-Host "=== Login OK, prompt detected ==="
    Write-Host $acc.ToString()
    $acc.Clear() | Out-Null

    foreach ($cmd in $Commands) {
        Write-Host "`n===== CMD: $cmd ====="
        Send-Line ($cmd + " ; echo __RC=`$?__")
        $m = Wait-Match $acc '__RC=\d+__' $StepTimeoutSec "command end marker ($cmd)"
        $out = $acc.ToString()
        # strip echoed command line (first line) for readability
        $nl = $out.IndexOf("`n")
        if ($nl -ge 0 -and $out.Substring(0, $nl).Contains($cmd.Substring(0, [Math]::Min(20, $cmd.Length)))) {
            $out = $out.Substring($nl + 1)
        }
        Write-Host $out
        $acc.Clear() | Out-Null
    }
}
finally {
    $client.Close()
}
