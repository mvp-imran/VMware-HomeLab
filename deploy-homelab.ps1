<#
.SYNOPSIS
    One-Click VMware Home Lab Deployer (Terraform Wrapper for SuperComputer 128GB/1TB).
.DESCRIPTION
    Reads a single Admin Input file (terraform/admin-inputs.tfvars), validates Terraform,
    shows a clean execution plan, and deploys (or destroys) the complete production-feel
    VMware Cloud Foundation (VCF) Home Lab in one click.
.EXAMPLE
    .\deploy-homelab.ps1
    .\deploy-homelab.ps1 -AutoApprove
    .\deploy-homelab.ps1 -Destroy
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$InputFile = "admin-inputs.tfvars",

    [Parameter(Mandatory = $false)]
    [switch]$AutoApprove,

    [Parameter(Mandatory = $false)]
    [switch]$Destroy
)

$ErrorActionPreference = "Stop"
$TfDir = Join-Path $PSScriptRoot "terraform"
$VarFilePath = Join-Path $TfDir $InputFile

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "  VMware-HomeLab | One-Click Terraform Deployer (SuperComputer)" -ForegroundColor Cyan
Write-Host "==================================================================" -ForegroundColor Cyan

# 1. Verify Terraform CLI is installed
if (-not (Get-Command terraform -ErrorAction SilentlyContinue)) {
    Write-Host "[ERROR] Terraform CLI not found. Install via: winget install Hashicorp.Terraform" -ForegroundColor Red
    exit 1
}

# 2. Verify Single Admin Input File exists
if (-not (Test-Path $VarFilePath)) {
    Write-Host "[ACTION REQUIRED] Admin input file not found at: $VarFilePath" -ForegroundColor Yellow
    Write-Host "Copy the example file and fill in your SuperComputer details first:" -ForegroundColor Yellow
    Write-Host "  Copy-Item '$TfDir\admin-inputs.tfvars.example' '$VarFilePath'" -ForegroundColor Green
    exit 1
}

Push-Location $TfDir
try {
    Write-Host "`n[1/3] Initializing Terraform providers..." -ForegroundColor Yellow
    terraform init -upgrade

    Write-Host "`n[2/3] Validating configuration..." -ForegroundColor Yellow
    terraform validate

    if ($Destroy) {
        Write-Host "`n[3/3] Destroying Home Lab resources..." -ForegroundColor Red
        if ($AutoApprove) {
            terraform destroy -var-file="$InputFile" -auto-approve
        } else {
            terraform destroy -var-file="$InputFile"
        }
    } else {
        Write-Host "`n[3/3] Deploying Production-Feel VMware Home Lab..." -ForegroundColor Green
        if ($AutoApprove) {
            terraform apply -var-file="$InputFile" -auto-approve
        } else {
            terraform apply -var-file="$InputFile"
        }
    }
} finally {
    Pop-Location
}
