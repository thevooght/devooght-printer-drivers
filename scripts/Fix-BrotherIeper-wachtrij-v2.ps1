# Fix-BrotherIeper-wachtrij-v2.ps1
# Intune Platformscript (draait als SYSTEM).
# Herbouwt de corrupte wachtrij naar de Brother MFC-L6710DW in Ieper
# (RAW 9100 -> 192.168.150.226), voor ZOWEL Ieper- als Hooglede-gebruikers.
# Matcht de wachtrij op EXACTE naam OF op poort-host .226, zodat het werkt
# ongeacht hoe de wachtrij lokaal heet. Doet niets (exit 0) op toestellen
# zonder die wachtrij. Idempotent. Faalt de herbouw -> exit 1 (Intune retryt).

$ErrorActionPreference = 'Stop'

$targetHost = '192.168.150.226'
$stdName    = 'Brother MFC-L6710DW (Ieper - Bureau)'
$portName   = 'IP_192.168.150.226'
$markerPath = 'HKLM:\SOFTWARE\Devooght\PrinterFix'
$markerName = 'BrotherIeper_Rebuild_v2'

$log = @()
function Log($m) { $script:log += "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m }

try {
    # poorten die naar de Ieper-Brother wijzen (host .226) of de standaardpoort
    $targetPortNames = @(
        Get-PrinterPort -ErrorAction SilentlyContinue |
            Where-Object { $_.PrinterHostAddress -eq $targetHost -or $_.Name -eq $portName } |
            Select-Object -ExpandProperty Name -Unique
    )

    # wachtrijen die matchen op exacte naam OF op een poort naar .226
    $queues = @(
        Get-Printer -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -eq $stdName -or ($targetPortNames -contains $_.PortName)
        }
    )

    if ($queues.Count -eq 0) {
        Log "Geen Brother-Ieper wachtrij op dit toestel - niets te doen"
        Write-Output ($log -join "`n")
        exit 0
    }

    # standaard Raw-9100-poort garanderen
    if (-not (Get-PrinterPort -Name $portName -ErrorAction SilentlyContinue)) {
        Add-PrinterPort -Name $portName -PrinterHostAddress $targetHost
        Log "Poort $portName aangemaakt -> $targetHost"
    } else {
        Log "Poort $portName bestond al"
    }

    # spooler herstarten (ruimt vastzittende taken/handles op)
    Restart-Service -Name Spooler -Force
    Start-Sleep -Seconds 5
    Log "Spooler herstart"

    foreach ($q in $queues) {
        $name   = $q.Name
        $driver = $q.DriverName

        $driverCandidates = @()
        if ($driver) { $driverCandidates += $driver }
        $driverCandidates += 'Brother MFC-L6710DW series'
        $driverCandidates += 'Brother MFC-L6710DW'
        $driverCandidates = $driverCandidates | Select-Object -Unique

        Remove-Printer -Name $name -ErrorAction SilentlyContinue
        Log "Wachtrij '$name' verwijderd (driver was: $driver)"

        $useDriver = $null
        foreach ($c in $driverCandidates) {
            if (Get-PrinterDriver -Name $c -ErrorAction SilentlyContinue) { $useDriver = $c; break }
        }
        if (-not $useDriver) {
            foreach ($c in $driverCandidates) {
                try { Add-PrinterDriver -Name $c -ErrorAction Stop; $useDriver = $c; break } catch {}
            }
        }
        if (-not $useDriver) { throw "Geen bruikbare Brother-driver voor '$name'" }

        Add-Printer -Name $name -DriverName $useDriver -PortName $portName
        if (-not (Get-Printer -Name $name -ErrorAction SilentlyContinue)) {
            throw "Wachtrij '$name' niet terug te vinden na heraanmaak"
        }
        Log "Wachtrij '$name' heraangemaakt met driver '$useDriver' op poort $portName"
    }

    # marker zetten (herbouw geslaagd)
    if (-not (Test-Path $markerPath)) { New-Item -Path $markerPath -Force | Out-Null }
    New-ItemProperty -Path $markerPath -Name $markerName -Value (Get-Date -Format 'yyyy-MM-dd HH:mm') -PropertyType String -Force | Out-Null
    Log "Marker gezet - herbouw geslaagd"

    Write-Output ($log -join "`n")
    exit 0
}
catch {
    Log "FOUT: $($_.Exception.Message)"
    Write-Output ($log -join "`n")
    exit 1
}
