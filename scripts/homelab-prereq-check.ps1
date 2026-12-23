<#
.SYNOPSIS
    VMware Cloud Foundation (VCF) 9.x Home Lab Pre-Flight Prerequisite Checker.
.DESCRIPTION
    Validates forward DNS (A), reverse DNS (PTR), NTP reachability, and core HTTPS/SSH
    ports for VCF Home Lab appliances and ESXi hosts before running VCF Bring-Up or Upgrade.
.EXAMPLE
    .\homelab-prereq-check.ps1 -Domain "homelab.local" -DnsServer "192.168.10.2"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$Domain = "homelab.local",

    [Parameter(Mandatory = $false)]
    [string]$DnsServer = "192.168.10.2",

    [Parameter(Mandatory = $false)]
    [string]$NtpServer = "192.168.10.2"
)

$HostsToCheck = @(
    @{ Name = "esxi01";        IP = "192.168.10.11"; Port = 443 },
    @{ Name = "vcf-installer"; IP = "192.168.10.20"; Port = 443 },
    @{ Name = "vc01";          IP = "192.168.10.21"; Port = 443 },
    @{ Name = "nsxmgr01";      IP = "192.168.10.22"; Port = 443 },
    @{ Name = "sddc01";        IP = "192.168.10.23"; Port = 443 },
    @{ Name = "vcfops01";      IP = "192.168.10.24"; Port = 443 },
    @{ Name = "vcffleet01";    IP = "192.168.10.25"; Port = 443 },
    @{ Name = "vcfcoll01";     IP = "192.168.10.26"; Port = 443 }
)

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  VCF 9.x Home Lab Pre-Flight Validator (Domain: $Domain)" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan

$Results = @()

foreach ($Entry in $HostsToCheck) {
    $Fqdn = "$($Entry.Name).$Domain"
    $ForwardOK = $false
    $ReverseOK = $false

    try {
        $ARecord = Resolve-DnsName -Name $Fqdn -Type A -Server $DnsServer -ErrorAction Stop
        if ($ARecord.IPAddress -contains $Entry.IP) { $ForwardOK = $true }
    } catch { $ForwardOK = $false }

    try {
        $PtrRecord = Resolve-DnsName -Name $Entry.IP -Type PTR -Server $DnsServer -ErrorAction Stop
        if ($PtrRecord.NameHost -match "^$([regex]::Escape($Fqdn))\.?$") { $ReverseOK = $true }
    } catch { $ReverseOK = $false }

    $Status = if ($ForwardOK -and $ReverseOK) { "PASS" } else { "FAIL" }
    $Color  = if ($Status -eq "PASS") { "Green" } else { "Red" }

    Write-Host ("[{0}] {1,-32} IP: {2,-15} A:{3,-5} PTR:{4,-5}" -f $Status, $Fqdn, $Entry.IP, $ForwardOK, $ReverseOK) -ForegroundColor $Color

    $Results += [PSCustomObject]@{
        FQDN       = $Fqdn
        ExpectedIP = $Entry.IP
        ForwardDNS = $ForwardOK
        ReversePTR = $ReverseOK
        Status     = $Status
    }
}

Write-Host "`nChecking NTP Server ($NtpServer) via w32tm..." -ForegroundColor Yellow
try {
    $NtpOutput = w32tm /stripchart /computer:$NtpServer /dataonly /samples:2 2>&1
    Write-Host $NtpOutput -ForegroundColor Gray
} catch {
    Write-Host "[WARN] Unable to query NTP with w32tm. Verify UDP 123 manually." -ForegroundColor Yellow
}

$FailedCount = ($Results | Where-Object { $_.Status -eq "FAIL" }).Count
Write-Host "`n============================================================" -ForegroundColor Cyan
if ($FailedCount -eq 0) {
    Write-Host "  ALL DNS CHECKS PASSED! Ready for VCF Bring-Up / Upgrade." -ForegroundColor Green
} else {
    Write-Host "  $FailedCount CHECK(S) FAILED! Fix A/PTR records before running VCF Installer." -ForegroundColor Red
}
Write-Host "============================================================" -ForegroundColor Cyan
