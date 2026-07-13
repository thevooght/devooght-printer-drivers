# =====================================================================
# Deploy-Printers-Hooglede.ps1            (Devooght IT - 29/06/2026)
# ---------------------------------------------------------------------
# Installeert ALLE Devooght-printers DRIVERLOOS via IPP Everywhere
# (Microsoft IPP Class Driver) met duidelijke namen + locatie, en zet
# de Hooglede-winkelprinter als standaard.
#
#   -> Intune: toewijzen aan groep "Devooght - Hooglede PCs"
#   -> Intune-instelling: "Dit script uitvoeren met de aanmeldgegevens
#      van de aangemelde gebruiker" = JA  (nodig voor standaardprinter)
#   -> Geen driverbestanden nodig. Werkt op Win10 IoT LTSC 19044.
#
# Cross-site (Ieper-printers vanaf Hooglede) lukt pas als de SonicWall
# cross-site-regel (.10.x -> .150.x) actief is; tot dan worden die
# overgeslagen en blijft het script "incompleet" -> Intune herprobeert
# automatisch tot alles binnen is.
# =====================================================================

$ErrorActionPreference = 'Stop'

# Naam ; IPP-URL ; Locatie
$Printers = @(
    @{ Name='Brother MFC-L6710DW (Hooglede - Winkel)'; Url='http://192.168.10.32:631/ipp/print';  Loc='Hooglede - Winkel' }
    @{ Name='Brother MFC-L5750DW (Hooglede - Bureau)'; Url='http://192.168.10.99:631/ipp/print';  Loc='Hooglede - Bureau' }
    @{ Name='Brother MFC-L6710DW (Ieper)';            Url='http://192.168.150.226:631/ipp/print'; Loc='Ieper' }
    @{ Name='TOSHIBA e-STUDIO385S (Ieper)';           Url='http://192.168.150.215:631/ipp/print'; Loc='Ieper' }
)

# Standaardprinter op deze vestiging:
$DefaultPrinter = 'Brother MFC-L6710DW (Hooglede - Winkel)'

$fail = 0
foreach ($p in $Printers) {
    if (Get-Printer -Name $p.Name -ErrorAction SilentlyContinue) {
        Write-Host "OK (bestond): $($p.Name)"
        continue
    }
    try {
        Add-Printer -Name $p.Name -IppURL $p.Url -Location $p.Loc -ErrorAction Stop
        Write-Host "OK (nieuw):   $($p.Name)  ->  $($p.Url)"
    } catch {
        $fail++
        Write-Host "!! Niet bereikbaar/overgeslagen: $($p.Name)  ($($p.Url))  - $($_.Exception.Message)"
    }
}

# Standaardprinter zetten (werkt in gebruikerscontext)
try {
    $d = Get-CimInstance Win32_Printer -Filter "Name='$($DefaultPrinter.Replace("'","''"))'" -ErrorAction Stop
    if ($d) { Invoke-CimMethod -InputObject $d -MethodName SetDefaultPrinter | Out-Null; Write-Host "Standaardprinter: $DefaultPrinter" }
} catch { Write-Host "Standaardprinter nog niet aanwezig - volgt zodra de printer is toegevoegd." }

if ($fail -gt 0) { Write-Host "Nog $fail printer(s) niet toegevoegd (cross-site? firewall?). Intune herprobeert."; exit 1 }
Write-Host "Alle printers aanwezig."; exit 0
