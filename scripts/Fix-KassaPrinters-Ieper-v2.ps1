# =====================================================================
# Fix-KassaPrinters-Ieper v2  (29/06/2026)
# Zet de Brother (IEPER) en de Toshiba van hun onbetrouwbare WSD-poort
# naar een VASTE TCP/IP-poort (RAW 9100, SNMP uit) zodat ze niet meer
# "wegvallen". Brother staat nu op het OT-net (192.168.150.226);
# Toshiba blijft voorlopig op CORP (192.168.100.215).
#
# Draai dit als ADMINISTRATOR op elke Ieper-PC.
#   (Rechtsklik PowerShell -> Als administrator uitvoeren, dan dit script)
# =====================================================================

$ErrorActionPreference = 'Continue'

function Set-FixedPort {
    param([string]$PrinterMatch, [string]$Ip)
    $portName = "IP_$Ip"
    if (-not (Get-PrinterPort -Name $portName -ErrorAction SilentlyContinue)) {
        Add-PrinterPort -Name $portName -PrinterHostAddress $Ip
        Write-Host "Poort aangemaakt: $portName"
    }
    # SNMP uit op de poort -> voorkomt het 'wegvallen' van de printer
    Set-PrinterPort -Name $portName -SNMP 0 -ErrorAction SilentlyContinue
    $printers = Get-Printer | Where-Object { $_.Name -like $PrinterMatch }
    if (-not $printers) { Write-Host "!! Geen printer gevonden voor: $PrinterMatch"; return }
    foreach ($p in $printers) {
        Set-Printer -Name $p.Name -PortName $portName
        Write-Host ("OK: '{0}'  ->  {1}  ({2})" -f $p.Name, $portName, $Ip)
    }
}

# Brother Ieper -> OT 192.168.150.226
Set-FixedPort -PrinterMatch "*IEPER*L6710*" -Ip "192.168.150.226"

# Toshiba hoofdprinter (NIET de Fax) -> OT 192.168.150.215  (sinds 29/06 op OT)
Set-FixedPort -PrinterMatch "TOSHIBA e-STUDIO385S" -Ip "192.168.150.215"

Restart-Service Spooler -Force
Write-Host ""
Write-Host "Klaar. Controleer met:  Get-Printer | ft Name,PortName"
Write-Host "Print daarna een testpagina op de Brother en op de Toshiba."
