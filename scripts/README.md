# Devooght printer-deploy scripts (Intune platformscripts)

Kanonieke oplossing: **Deploy-Printers.ps1** — installeert de ECHTE drivers
(uit de release-zip van deze repo), verwijdert driverloze/dubbele kopieen en
herbouwt alle printers op vaste TCP/IP RAW 9100 (SNMP uit). Toewijzen aan
"Devooght - Ieper PCs" EN "Devooght - Hooglede PCs", uitvoeren als SYSTEM.

## Printers
| Printer | IP | Driver |
|---|---|---|
| Brother MFC-L6710DW (Hooglede - Winkel) | 192.168.10.32 | Brother MFC-L6710DW series |
| Brother MFC-L5750DW (Hooglede - Bureau) | 192.168.10.99 | Brother MFC-L5750DW series |
| Brother MFC-L6710DW (Ieper - Bureau) | 192.168.150.226 | Brother MFC-L6710DW series |
| TOSHIBA e-STUDIO385S (Ieper - Winkel) | 192.168.150.215 | TOSHIBA Universal Printer 2 |

## Drivers (release v1 zip: devooght-printerdrivers.zip)
- Brother_oem41\brprm20a.inf -> Brother MFC-L6710DW series
- Brother_oem44\brprm15a.inf -> Brother MFC-L5750DW series
- TOSHIBA_oem51\esf6u.inf     -> TOSHIBA Universal Printer 2

## Overige scripts (historisch / band-aid — vervangen door Deploy-Printers.ps1)
- Deploy-Printers-Hooglede.ps1 / -Ieper.ps1 : oude DRIVERLOZE IPP-aanpak (Microsoft
  IPP Class Driver). Oorzaak van traag printen -> niet meer gebruiken.
- Fix-KassaPrinters-Ieper-v2.ps1 : zet enkel de poort (gebruikt Set-PrinterPort dat
  op Win10 IoT LTSC 19044 niet bestaat -> faalt). Raakt de driver niet aan.
- Fix-BrotherIeper-wachtrij-v2.ps1 : gerichte wachtrij-herbouw Brother Ieper
  (Ieper+Hooglede). Hergebruikt bestaande driver -> lost driverloos NIET op.
  Interim; opgegaan in Deploy-Printers.ps1.
