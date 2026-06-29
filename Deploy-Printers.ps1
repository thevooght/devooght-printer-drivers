# =====================================================================
# Deploy-Printers.ps1                      (Devooght IT - 29/06/2026)
# ---------------------------------------------------------------------
# Intune-platformscript: installeert de ECHTE printerdrivers (gehost op
# GitHub) en voegt alle Devooght-printers toe als vaste TCP/IP-wachtrij
# (RAW 9100, SNMP uit) met nette namen "Model (Vestiging - Plaats)".
# Detecteert zelf Hooglede vs Ieper en zet de lokale Brother als
# standaard. Werkt op Win10 IoT LTSC 19044 en Win11.
#
#   -> Intune: toewijzen aan "Devooght - Hooglede PCs" EN "Devooght - Ieper PCs"
#   -> Uitvoeren in SYSTEM-context (run as logged-on user = NEE; admin
#      nodig voor driver-install).
#   -> Herprobeert vanzelf (exit 1) tot alle printers binnen zijn -
#      cross-site komt erbij zodra de SonicWall-regel staat.
# =====================================================================

$ErrorActionPreference = 'Continue'
$DriverZipUrl = 'https://github.com/thevooght/devooght-printer-drivers/releases/download/v1/devooght-printerdrivers.zip'

# --- te installeren drivers (map\inf ; driver-naam) ---
$Drivers = @(
    @{ Inf='Brother_oem41\brprm20a.inf'; Name='Brother MFC-L6710DW series' }
    @{ Inf='Brother_oem44\brprm15a.inf'; Name='Brother MFC-L5750DW series' }
    @{ Inf='TOSHIBA_oem51\esf6u.inf';    Name='TOSHIBA Universal Printer 2' }
)

# --- printers (naam ; ip ; driver ; locatie) ---
$Printers = @(
    @{ Name='Brother MFC-L6710DW (Hooglede - Winkel)'; Ip='192.168.10.32';  Drv='Brother MFC-L6710DW series'; Loc='Hooglede - Winkel' }
    @{ Name='Brother MFC-L5750DW (Hooglede - Bureau)'; Ip='192.168.10.99';  Drv='Brother MFC-L5750DW series'; Loc='Hooglede - Bureau' }
    @{ Name='Brother MFC-L6710DW (Ieper)';            Ip='192.168.150.226'; Drv='Brother MFC-L6710DW series'; Loc='Ieper' }
    @{ Name='TOSHIBA e-STUDIO385S (Ieper)';           Ip='192.168.150.215'; Drv='TOSHIBA Universal Printer 2'; Loc='Ieper' }
)

# --- vestiging bepalen uit lokaal IP ---
$ips  = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notmatch '^(127|169)' }).IPAddress
$site = if ($ips -match '^192\.168\.10\.') { 'Hooglede' } elseif ($ips -match '^192\.168\.(100|150)\.') { 'Ieper' } else { 'Onbekend' }
$Default = if ($site -eq 'Ieper') { 'Brother MFC-L6710DW (Ieper)' } else { 'Brother MFC-L6710DW (Hooglede - Winkel)' }
Write-Host "Vestiging gedetecteerd: $site  (standaard: $Default)"

function Set-DefaultForUser([string]$printer) {
    try {
        $u = (Get-CimInstance Win32_ComputerSystem).UserName
        if (-not $u) { Write-Host "Geen aangemelde gebruiker - standaard niet gezet."; return }
        $sid = (New-Object System.Security.Principal.NTAccount($u)).Translate([System.Security.Principal.SecurityIdentifier]).Value
        $key = "Registry::HKEY_USERS\$sid\Software\Microsoft\Windows NT\CurrentVersion\Windows"
        if (Test-Path $key) {
            Set-ItemProperty -Path $key -Name Device -Value "$printer,winspool,Ne00:" -ErrorAction Stop
            Write-Host "Standaardprinter gezet voor $u : $printer"
        }
    } catch { Write-Host "Standaard zetten overgeslagen: $($_.Exception.Message)" }
}

# --- snel klaar als alles al bestaat ---
$missing = $Printers | Where-Object { -not (Get-Printer -Name $_.Name -ErrorAction SilentlyContinue) }
if (-not $missing) { Write-Host "Alle printers al aanwezig."; Set-DefaultForUser $Default; exit 0 }

# --- drivers downloaden + installeren ---
$tmp = Join-Path $env:TEMP 'devooght_drv'
try {
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    $zip = Join-Path $tmp 'drv.zip'
    Write-Host "Drivers downloaden..."
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $DriverZipUrl -OutFile $zip -UseBasicParsing
    Expand-Archive -Path $zip -DestinationPath $tmp -Force
    foreach ($d in $Drivers) {
        $inf = Join-Path $tmp $d.Inf
        if (Test-Path $inf) {
            & pnputil.exe /add-driver "$inf" /install | Out-Null
            if (-not (Get-PrinterDriver -Name $d.Name -ErrorAction SilentlyContinue)) {
                Add-PrinterDriver -Name $d.Name -ErrorAction SilentlyContinue
            }
            Write-Host "Driver klaar: $($d.Name)"
        } else { Write-Host "!! inf niet gevonden: $($d.Inf)" }
    }
} catch { Write-Host "!! Driver-download/installatie faalde: $($_.Exception.Message)" }

# --- poorten + printers ---
$fail = 0
foreach ($p in $Printers) {
    $port = "IP_$($p.Ip)"
    if (-not (Get-PrinterPort -Name $port -ErrorAction SilentlyContinue)) {
        Add-PrinterPort -Name $port -PrinterHostAddress $p.Ip -ErrorAction SilentlyContinue
    }
    # SNMP uit via WMI (Set-PrinterPort bestaat niet op deze build)
    Get-WmiObject Win32_TCPIPPrinterPort -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq $port } | ForEach-Object { $_.SNMPEnabled = $false; $_.Put() | Out-Null }

    if (Get-Printer -Name $p.Name -ErrorAction SilentlyContinue) { Write-Host "OK (bestond): $($p.Name)"; continue }
    if (-not (Get-PrinterDriver -Name $p.Drv -ErrorAction SilentlyContinue)) { $fail++; Write-Host "!! driver mist voor $($p.Name)"; continue }
    try {
        Add-Printer -Name $p.Name -DriverName $p.Drv -PortName $port -Location $p.Loc -ErrorAction Stop
        Write-Host "OK (nieuw):   $($p.Name)  ->  $($p.Ip)"
    } catch { $fail++; Write-Host "!! kon $($p.Name) niet toevoegen: $($_.Exception.Message)" }
}

Set-DefaultForUser $Default

if ($fail -gt 0) { Write-Host "Nog $fail printer(s) open (cross-site/firewall?) - Intune herprobeert."; exit 1 }
Write-Host "Klaar - alle printers aanwezig."; exit 0
