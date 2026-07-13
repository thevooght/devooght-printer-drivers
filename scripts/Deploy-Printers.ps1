# =====================================================================
# Deploy-Printers.ps1                      (Devooght IT - 30/06/2026)
# ---------------------------------------------------------------------
# Intune-platformscript: installeert de ECHTE printerdrivers (gehost op
# GitHub) en voegt alle Devooght-printers toe als vaste TCP/IP-wachtrij
# (RAW 9100, SNMP uit) met nette namen "Model (Vestiging - Plaats)".
# Detecteert zelf Hooglede vs Ieper en zet de lokale Brother als
# standaard. Werkt op Win10 IoT LTSC 19044 en Win11.
#
# NIEUW 30/06: ruimt eerst oude/dubbele netwerk-kopieen van ONZE
#   toestellen op (driverloze IPP/WSD-versies, of printers op een van
#   onze 4 doel-IP's). USB/fysiek aangesloten printers (bv. Zebra) en
#   virtuele printers (PDF/OneNote/Fax/XPS) blijven ALTIJD behouden,
#   net als onbekende/onafhankelijke netwerkprinters.
#
#   -> Intune: toewijzen aan "Devooght - Hooglede PCs" EN "Devooght - Ieper PCs"
#   -> Uitvoeren in SYSTEM-context (run as logged-on user = NEE; admin
#      nodig voor driver-install).
#   -> Herprobeert vanzelf (exit 1) tot alle printers binnen zijn -
#      cross-site komt erbij zodra de SonicWall-regel staat.
# =====================================================================

$ErrorActionPreference = 'Continue'
try { Start-Transcript -Path "$env:ProgramData\Devooght-Printers.log" -Append -ErrorAction SilentlyContinue | Out-Null } catch {}
Write-Host "==== Deploy-Printers run $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') op $env:COMPUTERNAME ===="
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
    @{ Name='Brother MFC-L6710DW (Ieper - Bureau)';   Ip='192.168.150.226'; Drv='Brother MFC-L6710DW series'; Loc='Ieper - Bureau' }
    @{ Name='TOSHIBA e-STUDIO385S (Ieper - Winkel)';  Ip='192.168.150.215'; Drv='TOSHIBA Universal Printer 2'; Loc='Ieper - Winkel' }
)

# --- vestiging bepalen uit lokaal IP ---
$ips  = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notmatch '^(127|169)' }).IPAddress
$site = if ($ips -match '^192\.168\.10\.') { 'Hooglede' } elseif ($ips -match '^192\.168\.(100|150)\.') { 'Ieper' } else { 'Onbekend' }
$Default = if ($site -eq 'Ieper') { 'TOSHIBA e-STUDIO385S (Ieper - Winkel)' } else { 'Brother MFC-L6710DW (Hooglede - Winkel)' }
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

# =====================================================================
# OPKUISEN: oude/dubbele netwerk-kopieen van ONZE toestellen verwijderen
# (gericht). Behoudt ALTIJD: onze 4 doelprinters, USB/fysiek aangesloten
# printers en virtuele printers. Onbekende netwerkprinters blijven ook.
# =====================================================================
$TargetNames = @($Printers | ForEach-Object { $_.Name })
$TargetIPs   = @($Printers | ForEach-Object { $_.Ip }) + @('192.168.100.226')  # incl. oud Ieper-subnet
$OurModels   = @('*L6710DW*','*L5750DW*','*e-STUDIO*','*eSTUDIO*','*385S*')
$OurDrivers  = @($Drivers | ForEach-Object { $_.Name })
$KeepDrvLike = @('*Print To PDF*','*XPS Document Writer*','*OneNote*','*Shared Fax*','*Microsoft Software Printer*')
$KeepPortLike= @('PORTPROMPT:','nul:','SHRFAX:','XPSPort:','FILE:','Microsoft.Office.OneNote*')

function Test-KeepAlways($pr) {
    $port = "$($pr.PortName)"
    if ($port -match '^(USB|DOT4|LPT|COM|USBPRINT)') { return $true }   # fysiek aangesloten
    foreach ($k in $KeepPortLike) { if ($port -like $k) { return $true } }
    foreach ($k in $KeepDrvLike)  { if ($pr.DriverName -like $k) { return $true } }
    return $false
}
function Get-PrinterIPAddr($pr) {
    $cand = @("$($pr.PortName)")
    $po = Get-PrinterPort -Name $pr.PortName -ErrorAction SilentlyContinue
    if ($po) { $cand += "$($po.PrinterHostAddress)"; $cand += "$($po.Name)" }
    foreach ($c in $cand) { if ($c -match '(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})') { return $Matches[1] } }
    return $null
}

Write-Host "Opkuisen oude/dubbele printers van onze toestellen..."
foreach ($pr in (Get-Printer -ErrorAction SilentlyContinue)) {
    if ($TargetNames -contains $pr.Name) { continue }   # onze doelprinter -> behouden
    if (Test-KeepAlways $pr)             { continue }    # USB / virtueel -> behouden

    $ip       = Get-PrinterIPAddr $pr
    $isOurIP  = ($ip -and ($TargetIPs -contains $ip))
    $isOurMdl = $false; foreach ($m in $OurModels) { if ($pr.Name -like $m -or $pr.DriverName -like $m) { $isOurMdl = $true; break } }
    $isOurDrv = ($OurDrivers -contains $pr.DriverName)

    if ($isOurIP -or $isOurMdl -or $isOurDrv) {
        $oldPort = "$($pr.PortName)"
        try {
            Remove-Printer -Name $pr.Name -ErrorAction Stop
            Write-Host "  - verwijderd (dubbel): $($pr.Name)  [$oldPort]"
            if ($oldPort -notlike 'IP_*' -and -not (Get-Printer -ErrorAction SilentlyContinue | Where-Object { $_.PortName -eq $oldPort })) {
                Remove-PrinterPort -Name $oldPort -ErrorAction SilentlyContinue
            }
        } catch { Write-Host "  !! kon $($pr.Name) niet verwijderen: $($_.Exception.Message)" }
    }
}

# --- snel klaar als alles al bestaat MET DE JUISTE DRIVER ---
# FIX 13/07: bestaat de wachtrij wel maar op een verkeerde/driverloze driver
# (bv. 'Microsoft IPP Class Driver'), dan telt ze als 'te doen' -> wordt herbouwd.
$missing = $Printers | Where-Object {
    $q = Get-Printer -Name $_.Name -ErrorAction SilentlyContinue
    (-not $q) -or ($q.DriverName -ne $_.Drv)
}
if (-not $missing) { Write-Host "Alle printers al aanwezig met juiste driver."; Set-DefaultForUser $Default; exit 0 }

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

    $exist = Get-Printer -Name $p.Name -ErrorAction SilentlyContinue
    if ($exist -and $exist.DriverName -eq $p.Drv) { Write-Host "OK (bestond, juiste driver): $($p.Name)"; continue }
    if ($exist) {
        Remove-Printer -Name $p.Name -ErrorAction SilentlyContinue
        Write-Host "  ~ herbouw: '$($p.Name)' had verkeerde driver '$($exist.DriverName)' -> '$($p.Drv)'"
    }
    if (-not (Get-PrinterDriver -Name $p.Drv -ErrorAction SilentlyContinue)) { $fail++; Write-Host "!! driver mist voor $($p.Name)"; continue }
    try {
        Add-Printer -Name $p.Name -DriverName $p.Drv -PortName $port -Location $p.Loc -ErrorAction Stop
        Write-Host "OK (nieuw):   $($p.Name)  ->  $($p.Ip)"
    } catch { $fail++; Write-Host "!! kon $($p.Name) niet toevoegen: $($_.Exception.Message)" }
}

Set-DefaultForUser $Default

if ($fail -gt 0) { Write-Host "Nog $fail printer(s) open (cross-site/firewall?) - Intune herprobeert."; exit 1 }
Write-Host "Klaar - alle printers aanwezig."; exit 0
