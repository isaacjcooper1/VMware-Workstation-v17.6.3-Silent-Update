<#
SYNOPSIS
    Updates VMWare Workstation v17.6.3+ silently

DESCRIPTION
    This script updates VMWare Workstation v17.6.3+ silently. 
    Primary source: Archive.org VMware Workstation archive (static hosting)
    File expected size: ~401.4 MB (approx sanity check)

AUTHOR
    Isaac Cooper

DATE
    02-12-2026
#>

#------------------------ Config ------------------------
$Version        = '17.6.3'
$Build          = '24583834'
$FileName       = "VMware-workstation-full-$Version-$Build.exe"
$PrimaryURL     = "https://archive.org/download/vmwareworkstationarchive/17.x/$FileName"
$DownloadPath   = Join-Path $env:TEMP ("VMware-Workstation-$Version.exe")
$LogPath        = "C:\Windows\Temp\VMware-Workstation-$Version-Install.log"

# From Archive.org directory listing (approximate; used as sanity check, not a checksum)
# ~401.4 MB -> allow margin
$ExpectedMinBytes = 380MB
$ExpectedMaxBytes = 430MB

# Silent install args (no UI, no reboot; write log)
$InstallerArgs   = "/silent /norestart /log `"$LogPath`""

#------------------------ Helpers ------------------------
function Write-Info($msg) { Write-Host $msg -ForegroundColor Cyan }
function Write-Warn($msg) { Write-Host $msg -ForegroundColor Yellow }
function Write-Err ($msg) { Write-Host $msg -ForegroundColor Red }

function Invoke-DownloadWithRetry {
    param(
        [Parameter(Mandatory)] [string] $Url,
        [Parameter(Mandatory)] [string] $OutFile,
        [int] $MaxRetries = 3,
        [int] $DelaySeconds = 5
    )
    for ($i=1; $i -le $MaxRetries; $i++) {
        try {
            Write-Info "Download attempt $i/$($MaxRetries): $($Url)"
            Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing -TimeoutSec 600
            if (Test-Path $OutFile) { return $true }
        } catch {
            Write-Warn "Attempt $i failed: $($_.Exception.Message)"
            Start-Sleep -Seconds $DelaySeconds
        }
    }
    return $false
}

#------------------------ Download ------------------------
Write-Info "Starting VMware Workstation upgrade to version $Version (Build $Build)..."
Write-Info "Downloading installer to $DownloadPath"

if (-not (Invoke-DownloadWithRetry -Url $PrimaryURL -OutFile $DownloadPath)) {
    Write-Err "Failed to download from Archive.org after multiple attempts."
    Write-Warn "If your environment blocks Archive.org, download the installer from the Broadcom Support Portal and place it at: $DownloadPath"
    exit 1
}

#------------------------ Sanity check size ------------------------
try {
    $fi = Get-Item $DownloadPath -ErrorAction Stop
    Write-Info ("Downloaded size: {0:N0} bytes" -f $fi.Length)

    if ($fi.Length -lt $ExpectedMinBytes -or $fi.Length -gt $ExpectedMaxBytes) {
        Write-Warn "Downloaded file size is unexpected. Expected roughly 401 MB. Proceeding with caution."
    }
} catch {
    Write-Err "Unable to stat downloaded file: $($_.Exception.Message)"
    exit 1
}

# Optional: log SHA256 (for change control)
try {
    $hash = Get-FileHash -Path $DownloadPath -Algorithm SHA256
    Write-Info "SHA256: $($hash.Hash)"
} catch {
    Write-Warn "Could not compute SHA256: $($_.Exception.Message)"
}

#------------------------ Install / Upgrade ------------------------
Write-Info "Starting silent upgrade (this may take a few minutes)..."
try {
    $proc = Start-Process -FilePath $DownloadPath -ArgumentList $InstallerArgs -Wait -PassThru
} catch {
    Write-Err "Installer failed to start: $($_.Exception.Message)"
    exit 1
}

$code = $proc.ExitCode
switch ($code) {
    0      { Write-Info "VMware Workstation successfully upgraded to $Version."; break }
    3010   { Write-Warn "Upgrade completed, reboot required (exit code 3010)."; break }
    default {
        Write-Err "Installer returned exit code $code."
        Write-Warn "Check the log: $LogPath"
        exit $code
    }
}

Write-Info "Log file: $LogPath"
# Cleanup (optional)
# Remove-Item $DownloadPath -Force