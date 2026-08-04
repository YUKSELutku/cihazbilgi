$computer = Get-CimInstance -ClassName Win32_ComputerSystem
$operatingSystem = Get-CimInstance -ClassName Win32_OperatingSystem
$bios = Get-CimInstance -ClassName Win32_BIOS
$processor = Get-CimInstance -ClassName Win32_Processor |
    Select-Object -First 1

$windowsLicense = Get-CimInstance `
    -ClassName SoftwareLicensingProduct `
    -Filter "PartialProductKey IS NOT NULL" `
    -ErrorAction SilentlyContinue |
    Where-Object {
        $_.Name -like "Windows*"
    } |
    Select-Object -First 1

$network = Get-NetIPConfiguration -ErrorAction SilentlyContinue |
    Where-Object {
        $_.NetAdapter.Status -eq "Up" -and
        $_.IPv4Address -ne $null -and
        $_.IPv4Address.IPAddress -notlike "169.254.*" -and
        $_.IPv4DefaultGateway -ne $null
    } |
    Select-Object -First 1

$networkAdapter = if ($network) {
    Get-NetAdapter `
        -InterfaceIndex $network.InterfaceIndex `
        -ErrorAction SilentlyContinue
}

$ipInterface = if ($network) {
    Get-NetIPInterface `
        -InterfaceIndex $network.InterfaceIndex `
        -AddressFamily IPv4 `
        -ErrorAction SilentlyContinue
}

$officeRegistryPaths = @(
    "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*"
    "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
)

$office = Get-ItemProperty `
    -Path $officeRegistryPaths `
    -ErrorAction SilentlyContinue |
    Where-Object {
        $_.DisplayName -match "Microsoft 365|Microsoft Office"
    } |
    Select-Object -First 1

$disk = Get-CimInstance Win32_LogicalDisk |
    Where-Object {
        $_.DeviceID -eq $env:SystemDrive
    } |
    Select-Object -First 1

$lastBoot = $operatingSystem.LastBootUpTime
$uptime = (Get-Date) - $lastBoot

# Fiziksel veya ag yazicilarini topla.
# Microsoft Print to PDF, XPS, OneNote, Fax gibi sanal yazicilar filtrelenir.
$printers = Get-Printer -ErrorAction SilentlyContinue |
    Where-Object {
        $_.Name -notmatch "Microsoft Print to PDF|Microsoft XPS Document Writer|OneNote|Fax" -and
        $_.DriverName -notmatch "Microsoft Print To PDF|Microsoft XPS Document Writer|OneNote|Fax" -and
        $_.PortName -notmatch "PORTPROMPT:|XPSPort:|FILE:|NUL:"
    } |
    ForEach-Object {
        $printer = $_

        $port = Get-PrinterPort `
            -Name $printer.PortName `
            -ErrorAction SilentlyContinue

        $printerIp = if ($port -and $port.PrinterHostAddress) {
            $port.PrinterHostAddress
        }
        elseif ($printer.PortName -match '^\\\\') {
            "Paylasimli yazici"
        }
        elseif ($printer.PortName -match '^USB') {
            "USB yazici"
        }
        elseif ($printer.PortName -match '^WSD') {
            "WSD portu - IP dogrudan gorunmeyebilir"
        }
        else {
            "IP bulunamadi"
        }

        [PSCustomObject]@{
            YaziciAdi      = $printer.Name
            Surucu         = $printer.DriverName
            PortAdi        = $printer.PortName
            IPAdresi       = $printerIp

            PortNumarasi   = if ($port -and $port.PortNumber) {
                $port.PortNumber
            }
            else {
                "-"
            }

            Protokol       = if ($port -and $port.Protocol -eq 1) {
                "RAW"
            }
            elseif ($port -and $port.Protocol -eq 2) {
                "LPR"
            }
            else {
                "USB, WSD veya paylasimli"
            }

            SNMPAktif      = if ($port -and $null -ne $port.SNMPEnabled) {
                $port.SNMPEnabled
            }
            else {
                "-"
            }

            Paylasimli     = $printer.Shared

            PaylasimAdi    = if ($printer.ShareName) {
                $printer.ShareName
            }
            else {
                "-"
            }

            Varsayilan     = $printer.Default
            YaziciDurumu   = $printer.PrinterStatus
            IsSayisi       = $printer.JobCount

            Konum          = if ($printer.Location) {
                $printer.Location
            }
            else {
                "-"
            }

            Aciklama       = if ($printer.Comment) {
                $printer.Comment
            }
            else {
                "-"
            }
        }
    }

$result = [PSCustomObject]@{
    CihazAdi      = $env:COMPUTERNAME
    Kullanici     = $computer.UserName
    Marka         = $computer.Manufacturer
    Model         = $computer.Model
    SeriNo        = $bios.SerialNumber

    Domain        = $computer.Domain
    DomaineBagli  = if ($computer.PartOfDomain) {
        "Evet"
    }
    else {
        "Hayir"
    }

    Islemci       = $processor.Name
    RAMGB         = [math]::Round(
        $computer.TotalPhysicalMemory / 1GB,
        2
    )

    DiskToplamGB  = if ($disk) {
        [math]::Round($disk.Size / 1GB, 2)
    }
    else {
        "-"
    }

    DiskBosGB     = if ($disk) {
        [math]::Round($disk.FreeSpace / 1GB, 2)
    }
    else {
        "-"
    }

    AgAdaptoru    = if ($networkAdapter) {
        $networkAdapter.Name
    }
    else {
        "Bulunamadi"
    }

    MACAdresi     = if ($networkAdapter) {
        $networkAdapter.MacAddress
    }
    else {
        "Bulunamadi"
    }

    IPAdresi      = if ($network) {
        $network.IPv4Address.IPAddress -join ", "
    }
    else {
        "Bulunamadi"
    }

    Prefix        = if ($network) {
        $network.IPv4Address.PrefixLength -join ", "
    }
    else {
        "-"
    }

    Gateway       = if ($network -and $network.IPv4DefaultGateway) {
        $network.IPv4DefaultGateway.NextHop
    }
    else {
        "Bulunamadi"
    }

    DNS           = if ($network -and $network.DNSServer.ServerAddresses) {
        $network.DNSServer.ServerAddresses -join ", "
    }
    else {
        "Bulunamadi"
    }

    DHCP          = if ($ipInterface -and $ipInterface.Dhcp -eq "Enabled") {
        "Acik"
    }
    elseif ($ipInterface) {
        "Kapali"
    }
    else {
        "Bulunamadi"
    }

    WindowsSurumu = $operatingSystem.Caption
    WindowsMimari = $operatingSystem.OSArchitecture
    WindowsBuild  = $operatingSystem.BuildNumber

    WindowsLisans = if ($windowsLicense.LicenseStatus -eq 1) {
        "Lisansli"
    }
    else {
        "Lisanssiz veya kontrol edilmeli"
    }

    Office        = if ($office) {
        $office.DisplayName
    }
    else {
        "Office bulunamadi"
    }

    OfficeSurumu  = if ($office) {
        $office.DisplayVersion
    }
    else {
        "-"
    }

    SonAcilis     = $lastBoot

    CalismaSuresi = "$($uptime.Days) gun, $($uptime.Hours) saat, $($uptime.Minutes) dakika"

    YaziciSayisi  = @($printers).Count
}

# Masaustu yolunu otomatik bul.
$desktopPath = [Environment]::GetFolderPath("Desktop")

# Dosya adinda bilgisayar adi ve tarih bulunur.
$dateText = Get-Date -Format "yyyy-MM-dd_HH-mm"
$fileName = "$env:COMPUTERNAME-Envanter-$dateText.txt"
$filePath = Join-Path $desktopPath $fileName

# TXT dosyasini olustur.
"============================================================" |
    Out-File -FilePath $filePath -Encoding UTF8

"IT ENVANTER RAPORU" |
    Out-File -FilePath $filePath -Append -Encoding UTF8

"Olusturulma Tarihi : $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')" |
    Out-File -FilePath $filePath -Append -Encoding UTF8

"============================================================" |
    Out-File -FilePath $filePath -Append -Encoding UTF8

"`r`n=== CIHAZ BILGILERI ===`r`n" |
    Out-File -FilePath $filePath -Append -Encoding UTF8

$result |
    Format-List |
    Out-String -Width 300 |
    Out-File -FilePath $filePath -Append -Encoding UTF8

"`r`n=== YAZICI BILGILERI ===`r`n" |
    Out-File -FilePath $filePath -Append -Encoding UTF8

if (@($printers).Count -gt 0) {
    $printers |
        Format-List |
        Out-String -Width 300 |
        Out-File -FilePath $filePath -Append -Encoding UTF8
}
else {
    "Fiziksel veya ag yazicisi bulunamadi." |
        Out-File -FilePath $filePath -Append -Encoding UTF8
}

# Ekranda da goster.
Write-Host "`n=== CIHAZ BILGILERI ===" -ForegroundColor Cyan
$result | Format-List

Write-Host "`n=== YAZICI BILGILERI ===" -ForegroundColor Cyan

if (@($printers).Count -gt 0) {
    $printers | Format-List
}
else {
    Write-Host "Fiziksel veya ag yazicisi bulunamadi."
}

Write-Host "`nRapor masaustune kaydedildi:" -ForegroundColor Green
Write-Host $filePath -ForegroundColor Yellow

# Dosyayi otomatik olarak Not Defteri ile ac.
Start-Process notepad.exe -ArgumentList "`"$filePath`""
