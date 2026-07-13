# =====================================================================
# Export-PrinterDrivers.ps1               (Devooght IT - 29/06/2026)
# ---------------------------------------------------------------------
# Exporteert de ECHTE printer-drivers (Brother / Toshiba) van deze pc
# naar OneDrive, zodat ze in een Intune-driverpakket verpakt kunnen
# worden voor de automatische uitrol op alle kassa's + pc's.
#
#   Gebruik: rechtsklik dit bestand -> "Als administrator uitvoeren"
#            (of open een admin-PowerShell en voer het uit)
# =====================================================================

$ErrorActionPreference = 'Continue'

$dest = "C:\Users\cedri\OneDrive - devoplast.com\IT _ Devooght - Documenten\Printer-drivers"
New-Item -ItemType Directory -Force -Path $dest | Out-Null

Write-Host "Zoeken naar Brother/Toshiba printer-drivers op deze pc..." -ForegroundColor Cyan
$all = Get-WindowsDriver -Online | Where-Object { $_.ClassName -eq 'Printer' }
$want = $all | Where-Object { $_.ProviderName -match 'Brother|Toshiba' }

if (-not $want) {
    Write-Host "!! Geen Brother/Toshiba printer-driver gevonden." -ForegroundColor Yellow
    Write-Host "Alle aanwezige printer-drivers (geef deze lijst door):"
    $all | Sort-Object ProviderName | Format-Table Driver, ProviderName, Version, Date -Auto
    Read-Host "`nEnter om te sluiten"
    return
}

foreach ($d in $want) {
    $safe = ($d.ProviderName + '_' + ($d.Driver -replace '\.inf$','')) -replace '[^\w\.-]','_'
    $sub  = Join-Path $dest $safe
    New-Item -ItemType Directory -Force -Path $sub | Out-Null
    Write-Host ("Exporteren: {0}  {1}  (v{2})" -f $d.ProviderName, $d.Driver, $d.Version) -ForegroundColor Green
    & pnputil.exe /export-driver $d.Driver "$sub" | Out-Null
}

Write-Host "`nKLAAR. Drivers staan in:" -ForegroundColor Cyan
Write-Host "  $dest"
Get-ChildItem $dest -Directory | Format-Table Name -Auto
Read-Host "`nEnter om te sluiten"
