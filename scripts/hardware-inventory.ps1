
#!/usr/bin/env pwsh

# ============================================================
# CROSS-PLATFORM HARDWARE INVENTORY
#
# Supported operating systems:
#   - Windows 10 / 11
#   - Linux
#   - macOS
#
# Requirements:
#   - PowerShell 7+
#
# Optional Linux tools:
#   - dmidecode
#   - lshw
#   - lscpu
#   - lsblk
#
# Output:
#   hardware-inventory.txt
#   hardware-inventory.json
#   hardware-inventory.html
#
# Usage:
#   pwsh ./hardware-inventory.ps1
# ============================================================

$ErrorActionPreference = "Continue"

$ReportDirectory = (Get-Location).Path
$ReportDate = Get-Date
$Sections = [System.Collections.Generic.List[object]]::new()

# ------------------------------------------------------------
# DETECT OPERATING SYSTEM
# ------------------------------------------------------------

if ($IsWindows) {
    $OperatingSystem = "Windows"
}
elseif ($IsLinux) {
    $OperatingSystem = "Linux"
}
elseif ($IsMacOS) {
    $OperatingSystem = "macOS"
}
else {
    $OperatingSystem = "Unknown"
}

$Architecture = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()

# ------------------------------------------------------------
# HELPER: RUN NATIVE COMMANDS
# ------------------------------------------------------------

function Invoke-Native {
    param(
        [string]$Name,
        [string[]]$Arguments = @(),
        [switch]$Sudo
    )

    $Command = Get-Command $Name -ErrorAction SilentlyContinue

    if (-not $Command) {
        return "Command unavailable: $Name"
    }

    try {
        if ($Sudo -and $IsLinux -and (Get-Command sudo -ErrorAction SilentlyContinue)) {
            $Result = & sudo $Name @Arguments 2>&1 | Out-String -Width 240
        }
        else {
            $Result = & $Name @Arguments 2>&1 | Out-String -Width 240
        }

        if ([string]::IsNullOrWhiteSpace($Result)) {
            return "No information returned."
        }

        return $Result.Trim()
    }
    catch {
        return "Unable to retrieve information: $_"
    }
}

# ------------------------------------------------------------
# HELPER: ADD REPORT SECTION
# ------------------------------------------------------------

function Add-Section {
    param(
        [string]$Title,
        [string]$Description,
        [string]$Details
    )

    $Section = [PSCustomObject]@{
        Title       = $Title
        Description = $Description
        Details     = $Details
    }

    $Sections.Add($Section)

    Write-Host ""
    Write-Host "============================================================"
    Write-Host " $Title"
    Write-Host "============================================================"
    Write-Host $Description
    Write-Host ""
    Write-Host $Details
}

# ------------------------------------------------------------
# 1. OPERATING SYSTEM
# ------------------------------------------------------------

if ($IsWindows) {
    $OSInfo = Get-CimInstance Win32_OperatingSystem |
    Select-Object Caption, Version, BuildNumber, OSArchitecture

    $Details = $OSInfo | Format-List | Out-String
}
elseif ($IsLinux) {
    $Details = Invoke-Native "cat" @("/etc/os-release")
    $Details += "`nKernel:`n" + (Invoke-Native "uname" @("-a"))
}
elseif ($IsMacOS) {
    $Details = Invoke-Native "sw_vers"
    $Details += "`nKernel:`n" + (Invoke-Native "uname" @("-a"))
}
else {
    $Details = "Operating system not recognized."
}

Add-Section "1. OPERATING SYSTEM" `
    "Operating system, version, kernel and architecture." `
    $Details

# ------------------------------------------------------------
# 2. COMPUTER MANUFACTURER AND MODEL
# ------------------------------------------------------------

if ($IsWindows) {
    $Details = Get-CimInstance Win32_ComputerSystem |
    Select-Object Manufacturer, Model, SystemType, TotalPhysicalMemory |
    Format-List | Out-String
}
elseif ($IsLinux) {
    $Details = Invoke-Native "dmidecode" @("-t", "system") -Sudo
    if ($Details -like "Command unavailable*") {
        $Details = Invoke-Native "hostnamectl"
    }
}
elseif ($IsMacOS) {
    $Details = Invoke-Native "system_profiler" @("SPHardwareDataType")
}

Add-Section "2. COMPUTER INFORMATION" `
    "Manufacturer, product name, model and hardware identification." `
    $Details

# ------------------------------------------------------------
# 3. MOTHERBOARD INFORMATION
# ------------------------------------------------------------

if ($IsWindows) {
    $Details = Get-CimInstance Win32_BaseBoard |
    Select-Object Manufacturer, Product, Version, SerialNumber |
    Format-List | Out-String
}
elseif ($IsLinux) {
    $Details = Invoke-Native "dmidecode" @("-t", "baseboard") -Sudo
}
elseif ($IsMacOS) {
    $Details = "Motherboard details are integrated into Apple's hardware platform."
}

Add-Section "3. MOTHERBOARD" `
    "Motherboard manufacturer, product and version." `
    $Details

# ------------------------------------------------------------
# 4. BIOS / FIRMWARE
# ------------------------------------------------------------

if ($IsWindows) {
    $Details = Get-CimInstance Win32_BIOS |
    Select-Object Manufacturer, SMBIOSBIOSVersion, ReleaseDate |
    Format-List | Out-String
}
elseif ($IsLinux) {
    $Details = Invoke-Native "dmidecode" @("-t", "bios") -Sudo
}
elseif ($IsMacOS) {
    $Details = Invoke-Native "system_profiler" @("SPHardwareDataType")
}

Add-Section "4. BIOS / FIRMWARE" `
    "BIOS vendor, firmware version and release information." `
    $Details

# ------------------------------------------------------------
# 5. CPU INFORMATION
# ------------------------------------------------------------

if ($IsWindows) {
    $Details = Get-CimInstance Win32_Processor |
    Select-Object Name, Manufacturer, NumberOfCores,
    NumberOfLogicalProcessors, MaxClockSpeed, SocketDesignation |
    Format-List | Out-String
}
elseif ($IsLinux) {
    $Details = Invoke-Native "lscpu"
    if ($Details -like "Command unavailable*") {
        $Details = Invoke-Native "cat" @("/proc/cpuinfo")
    }
}
elseif ($IsMacOS) {
    $Details = "CPU model:`n" +
    (Invoke-Native "sysctl" @("-n", "machdep.cpu.brand_string"))
    $Details += "`nCPU information:`n" +
    (Invoke-Native "sysctl" @("hw.ncpu", "hw.physicalcpu", "hw.logicalcpu"))
}

Add-Section "5. CPU INFORMATION" `
    "Processor model, manufacturer, cores, threads and capabilities." `
    $Details

# ------------------------------------------------------------
# 6. MEMORY OVERVIEW
# ------------------------------------------------------------

if ($IsWindows) {
    $Details = Get-CimInstance Win32_OperatingSystem |
    Select-Object TotalVisibleMemorySize, FreePhysicalMemory |
    Format-List | Out-String

    $Details += "`nPhysical memory modules:`n"
    $Details += Get-CimInstance Win32_PhysicalMemory |
    Select-Object DeviceLocator, Manufacturer, PartNumber,
    Capacity, Speed, ConfiguredClockSpeed, MemoryType, SMBIOSMemoryType |
    Format-Table -AutoSize | Out-String -Width 240
}
elseif ($IsLinux) {
    $Details = Invoke-Native "free" @("-h")
    $Details += "`nInstalled memory modules:`n"
    $Details += Invoke-Native "dmidecode" @("-t", "memory") -Sudo
    $Details += "`nDetailed memory hardware:`n"
    $Details += Invoke-Native "lshw" @("-class", "memory") -Sudo
}
elseif ($IsMacOS) {
    $Details = "Installed memory:`n"
    $Details += Invoke-Native "sysctl" @("-n", "hw.memsize")
    $Details += "`nMemory information:`n"
    $Details += Invoke-Native "system_profiler" @("SPMemoryDataType")
    $Details += "`nVirtual memory:`n"
    $Details += Invoke-Native "vm_stat"
}

Add-Section "6. MEMORY INFORMATION" `
    "Installed RAM, capacity, modules, speed and memory usage." `
    $Details

# ------------------------------------------------------------
# 7. NETWORK HARDWARE
# ------------------------------------------------------------

if ($IsWindows) {
    $Details = Get-NetAdapter -IncludeHidden |
    Select-Object Name, InterfaceDescription, Status,
    MacAddress, LinkSpeed |
    Format-Table -AutoSize | Out-String -Width 240

    $Details += "`nIP configuration:`n"
    $Details += Get-NetIPConfiguration |
    Format-List | Out-String -Width 240
}
elseif ($IsLinux) {
    $Details = "Network interfaces:`n"
    $Details += Invoke-Native "ip" @("-br", "link")
    $Details += "`nIP addresses:`n"
    $Details += Invoke-Native "ip" @("-br", "address")
    $Details += "`nNetwork hardware and drivers:`n"
    $Details += Invoke-Native "lshw" @("-class", "network") -Sudo
}
elseif ($IsMacOS) {
    $Details = "Hardware ports:`n"
    $Details += Invoke-Native "networksetup" @("-listallhardwareports")
    $Details += "`nNetwork interfaces:`n"
    $Details += Invoke-Native "ifconfig"
    $Details += "`nNetwork services:`n"
    $Details += Invoke-Native "networksetup" @("-listallnetworkservices")
}

Add-Section "7. NETWORK INFORMATION" `
    "Network adapters, manufacturers, models, drivers, MAC and IP addresses." `
    $Details

# ------------------------------------------------------------
# 8. STORAGE DEVICES
# ------------------------------------------------------------

if ($IsWindows) {
    $Details = Get-CimInstance Win32_DiskDrive |
    Select-Object Model, Manufacturer, InterfaceType,
    MediaType, Size, SerialNumber |
    Format-List | Out-String

    $Details += "`nPhysical disks:`n"
    $Details += Get-PhysicalDisk -ErrorAction SilentlyContinue |
    Select-Object FriendlyName, MediaType, BusType, Size, HealthStatus |
    Format-Table -AutoSize | Out-String
}
elseif ($IsLinux) {
    $Details = Invoke-Native "lsblk" @(
        "-o", "NAME,MODEL,SIZE,TYPE,TRAN,ROTA,FSTYPE,MOUNTPOINTS"
    )
    $Details += "`nDetailed storage hardware:`n"
    $Details += Invoke-Native "lshw" @("-class", "disk", "-class", "storage") -Sudo
}
elseif ($IsMacOS) {
    $Details = Invoke-Native "diskutil" @("list")
    $Details += "`nDisk information:`n"
    $Details += Invoke-Native "system_profiler" @("SPStorageDataType")
}

Add-Section "8. STORAGE DEVICES" `
    "Disk manufacturer, model, capacity, interface and SSD/HDD identification." `
    $Details

# ------------------------------------------------------------
# 9. FILESYSTEM AND DISK SPACE
# ------------------------------------------------------------

if ($IsWindows) {
    $Details = Get-CimInstance Win32_LogicalDisk |
    Select-Object DeviceID, VolumeName, FileSystem, Size, FreeSpace |
    Format-Table -AutoSize | Out-String -Width 240
}
else {
    $Details = Invoke-Native "df" @("-h")
}

Add-Section "9. DISK SPACE" `
    "Filesystem capacity, used space and available space." `
    $Details

# ------------------------------------------------------------
# 10. SYSTEM SUMMARY
# ------------------------------------------------------------

$Summary = [PSCustomObject]@{
    Hostname        = [System.Net.Dns]::GetHostName()
    OperatingSystem = $OperatingSystem
    Architecture    = $Architecture
    ReportDate      = $ReportDate.ToString("o")
}

Add-Section "10. INVENTORY SUMMARY" `
    "Summary of the computer and inventory collection." `
($Summary | Format-List | Out-String)

# ------------------------------------------------------------
# 11. GENERATE REPORT FILES
# ------------------------------------------------------------

$Report = [PSCustomObject]@{
    GeneratedAt     = $ReportDate.ToString("o")
    Hostname        = [System.Net.Dns]::GetHostName()
    OperatingSystem = $OperatingSystem
    Architecture    = $Architecture
    Sections        = $Sections
}

# TEXT REPORT
$TextFile = Join-Path $ReportDirectory "hardware-inventory.txt"

$TextContent = @"
CROSS-PLATFORM HARDWARE INVENTORY
Generated: $($ReportDate.ToString("o"))
Hostname: $([System.Net.Dns]::GetHostName())
Operating System: $OperatingSystem
Architecture: $Architecture

"@

foreach ($Section in $Sections) {
    $TextContent += "`n============================================================`n"
    $TextContent += "$($Section.Title)`n"
    $TextContent += "$($Section.Description)`n"
    $TextContent += "============================================================`n"
    $TextContent += "$($Section.Details)`n"
}

Set-Content -Path $TextFile -Value $TextContent -Encoding utf8

# JSON REPORT
$JsonFile = Join-Path $ReportDirectory "hardware-inventory.json"

$Report |
ConvertTo-Json -Depth 10 |
Set-Content -Path $JsonFile -Encoding utf8


# ------------------------------------------------------------
# HTML REPORT - DARK TERMINAL THEME
# ------------------------------------------------------------

$HtmlFile = Join-Path $ReportDirectory "hardware-inventory.html"

# Generate navigation index and report sections
$HtmlNavigation = ""
$HtmlBody = ""

$Index = 0

foreach ($Section in $Sections) {

    $Index++

    # Create stable HTML anchor
    $SectionId = "section-$Index"

    $SafeTitle = [System.Net.WebUtility]::HtmlEncode($Section.Title)
    $SafeDescription = [System.Net.WebUtility]::HtmlEncode($Section.Description)
    $SafeDetails = [System.Net.WebUtility]::HtmlEncode($Section.Details)

    # Navigation entry
    $HtmlNavigation += @"
<a class="nav-link" href="#$SectionId">
    <span class="nav-number">$($Index.ToString("00"))</span>
    <span>$SafeTitle</span>
</a>
"@

    # Report section
    $HtmlBody += @"
<section class="report-section" id="$SectionId">

    <div class="section-header">
        <span class="section-number">$($Index.ToString("00"))</span>
        <div>
            <h2>$SafeTitle</h2>
            <p class="section-description">$SafeDescription</p>
        </div>
    </div>

    <pre>$SafeDetails</pre>

    <a class="back-to-top" href="#top">
        ↑ Back to top
    </a>

</section>
"@
}

# Encode metadata
$SafeHostname = [System.Net.WebUtility]::HtmlEncode(
    [System.Net.Dns]::GetHostName()
)

$SafeOS = [System.Net.WebUtility]::HtmlEncode($OperatingSystem)
$SafeArchitecture = [System.Net.WebUtility]::HtmlEncode($Architecture)
$SafeDate = [System.Net.WebUtility]::HtmlEncode(
    $ReportDate.ToString("yyyy-MM-dd HH:mm:ss")
)

# Complete HTML document
$HtmlContent = @"
<!DOCTYPE html>
<html lang="en">

<head>

<meta charset="UTF-8">

<meta name="viewport"
      content="width=device-width, initial-scale=1">

<title>Hardware Inventory - $SafeHostname</title>

<!-- Google Fonts -->
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>

<link href="https://fonts.googleapis.com/css2?family=Fira+Code:wght@400;500;600&family=Fira+Sans:wght@400;500;600;700&display=swap"
      rel="stylesheet">

<style>

/* ============================================================
   GLOBAL VARIABLES
   ============================================================ */

:root {

    --background: #111318;
    --sidebar: #181b22;
    --panel: #1c2029;
    --panel-secondary: #222733;

    --border: #303744;

    --text: #e6eaf0;
    --text-secondary: #9aa5b5;

    --accent: #70b7ff;
    --accent-hover: #a0d0ff;

    --terminal: #10141b;
    --terminal-text: #c9d5e5;

    --green: #8bd49c;

    --sidebar-width: 290px;
}

/* ============================================================
   GLOBAL STYLES
   ============================================================ */

* {
    box-sizing: border-box;
    scroll-behavior: smooth;
}

body {

    margin: 0;

    background: var(--background);
    color: var(--text);

    font-family: 'Fira Sans', sans-serif;

    line-height: 1.6;
}

/* ============================================================
   TOP HEADER
   ============================================================ */

.top-header {

    background: #181c24;

    border-bottom: 1px solid var(--border);

    padding: 24px 32px;

    position: sticky;
    top: 0;

    z-index: 100;

    backdrop-filter: blur(12px);
}

.top-header h1 {

    margin: 0;

    font-size: 24px;
    font-weight: 700;

    letter-spacing: -0.5px;
}

.top-header .subtitle {

    margin-top: 5px;

    color: var(--text-secondary);

    font-size: 13px;
}

/* ============================================================
   MAIN LAYOUT
   ============================================================ */

.layout {

    display: grid;

    grid-template-columns: var(--sidebar-width) minmax(0, 1fr);

    gap: 28px;

    max-width: 1800px;

    margin: auto;

    padding: 28px;
}

/* ============================================================
   SIDEBAR NAVIGATION
   ============================================================ */

.sidebar {

    position: sticky;

    top: 120px;

    align-self: start;

    max-height: calc(100vh - 145px);

    overflow-y: auto;

    background: var(--sidebar);

    border: 1px solid var(--border);

    border-radius: 12px;

    padding: 20px;
}

.sidebar h3 {

    margin: 0 0 15px 0;

    font-size: 14px;

    text-transform: uppercase;

    letter-spacing: 1px;

    color: var(--text-secondary);
}

.nav-link {

    display: flex;

    align-items: flex-start;

    gap: 12px;

    padding: 10px 9px;

    margin-bottom: 4px;

    border-radius: 7px;

    text-decoration: none;

    color: var(--text-secondary);

    font-size: 13px;

    transition: all 0.2s ease;
}

.nav-link:hover {

    background: var(--panel-secondary);

    color: var(--accent);
}

.nav-link:focus-visible,
.back-to-top:focus-visible {
    outline: 2px solid var(--accent);
    outline-offset: 3px;
}

.nav-number {

    font-family: 'Fira Code', monospace;

    font-size: 11px;

    color: var(--accent);

    min-width: 22px;
}

/* ============================================================
   CONTENT AREA
   ============================================================ */

.content {

    min-width: 0;
}

/* ============================================================
   METADATA PANEL
   ============================================================ */

.metadata {

    background: var(--panel);

    border: 1px solid var(--border);

    border-radius: 12px;

    padding: 22px;

    margin-bottom: 25px;

    display: grid;

    grid-template-columns: repeat(2, minmax(0, 1fr));

    gap: 18px;
}

.metadata-item {

    display: flex;

    flex-direction: column;

    gap: 4px;
}

.metadata-label {

    color: var(--text-secondary);

    font-size: 11px;

    text-transform: uppercase;

    letter-spacing: 1px;
}

.metadata-value {

    font-size: 14px;

    font-weight: 600;

    overflow-wrap: anywhere;
}

/* ============================================================
   REPORT SECTIONS
   ============================================================ */

.report-section {

    background: var(--panel);

    border: 1px solid var(--border);

    border-radius: 12px;

    padding: 25px;

    margin-bottom: 24px;

    scroll-margin-top: 105px;
}

.report-section:target {

    border-color: var(--accent);

    box-shadow: 0 0 0 1px var(--accent);
}

/* Section header */

.section-header {

    display: flex;

    align-items: flex-start;

    gap: 15px;

    margin-bottom: 20px;
}

.section-number {

    display: flex;

    align-items: center;

    justify-content: center;

    min-width: 38px;
    height: 38px;

    background: #24394f;

    border-radius: 8px;

    color: var(--accent);

    font-family: 'Fira Code', monospace;

    font-size: 13px;

    font-weight: 600;
}

.section-header h2 {

    margin: 0;

    font-size: 19px;

    font-weight: 600;
}

.section-description {

    margin: 4px 0 0 0;

    color: var(--text-secondary);

    font-size: 13px;
}

/* ============================================================
   TERMINAL OUTPUT
   ============================================================ */

pre {

    background: var(--terminal);

    border: 1px solid #29313e;

    border-left: 3px solid var(--green);

    border-radius: 8px;

    padding: 20px;

    margin: 0;

    overflow-x: auto;

    white-space: pre-wrap;

    overflow-wrap: anywhere;

    color: var(--terminal-text);

    font-family: 'Fira Code', monospace;

    font-size: 12px;

    line-height: 1.8;
}

/* ============================================================
   BACK TO TOP
   ============================================================ */

.back-to-top {

    display: inline-block;

    margin-top: 17px;

    color: var(--accent);

    font-size: 12px;

    text-decoration: none;

    transition: color 0.2s ease;
}

.back-to-top:hover {

    color: var(--accent-hover);

    text-decoration: underline;
}

/* ============================================================
   FOOTER
   ============================================================ */

.footer {

    text-align: center;

    padding: 30px;

    color: var(--text-secondary);

    font-size: 12px;
}

/* ============================================================
   RESPONSIVE LAYOUT
   ============================================================ */

@media (max-width: 950px) {

    .layout {

        grid-template-columns: 1fr;

        padding: 18px;
    }

    .sidebar {

        position: relative;

        top: 0;

        max-height: 350px;
    }

    .top-header {

        position: relative;
    }
}

@media (max-width: 600px) {

    .top-header {

        padding: 18px;
    }

    .top-header h1 {

        font-size: 20px;
    }

    .layout {

        padding: 12px;
    }

    .report-section {

        padding: 16px;
    }

    .metadata {

        grid-template-columns: 1fr;
    }

    pre {

        font-size: 11px;

        padding: 13px;
    }
}

/* ============================================================
   PRINT STYLES
   ============================================================ */

@media print {

    body {

        background: white;
        color: black;
    }

    .top-header,
    .sidebar,
    .back-to-top {

        display: none;
    }

    .layout {

        display: block;
        padding: 0;
    }

    .report-section,
    .metadata {

        background: white;
        color: black;
        border: 1px solid #ccc;
        box-shadow: none;

        break-inside: avoid;
    }

    pre {

        background: #f5f5f5;
        color: black;
        border: 1px solid #ccc;
    }
}

</style>

</head>

<body id="top">

<!-- ========================================================
     HEADER
     ======================================================== -->

<header class="top-header">

    <h1>Hardware Inventory</h1>

    <div class="subtitle">
        $SafeHostname
        &nbsp;·&nbsp;
        $SafeOS
        &nbsp;·&nbsp;
        $SafeArchitecture
    </div>

</header>

<!-- ========================================================
     MAIN LAYOUT
     ======================================================== -->

<div class="layout">

    <!-- NAVIGATION INDEX -->

    <aside class="sidebar">

        <h3>Inventory Index</h3>

        $HtmlNavigation

    </aside>

    <!-- MAIN CONTENT -->

    <main class="content">

        <!-- SYSTEM METADATA -->

        <div class="metadata">

            <div class="metadata-item">
                <span class="metadata-label">Hostname</span>
                <span class="metadata-value">$SafeHostname</span>
            </div>

            <div class="metadata-item">
                <span class="metadata-label">Operating System</span>
                <span class="metadata-value">$SafeOS</span>
            </div>

            <div class="metadata-item">
                <span class="metadata-label">Architecture</span>
                <span class="metadata-value">$SafeArchitecture</span>
            </div>

            <div class="metadata-item">
                <span class="metadata-label">Generated</span>
                <span class="metadata-value">$SafeDate</span>
            </div>

        </div>

        <!-- HARDWARE REPORT -->

        $HtmlBody

    </main>

</div>

<!-- ========================================================
     FOOTER
     ======================================================== -->

<footer class="footer">

    Hardware Inventory Report
    &nbsp;·&nbsp;
    Generated by PowerShell

</footer>

</body>
</html>
"@

Set-Content -Path $HtmlFile -Value $HtmlContent -Encoding utf8

Write-Host "HTML report generated: $HtmlFile"


# ------------------------------------------------------------
# FINISHED
# ------------------------------------------------------------

Write-Host ""
Write-Host "============================================================"
Write-Host " HARDWARE INVENTORY COMPLETED"
Write-Host "============================================================"
Write-Host ""
Write-Host "Operating system: $OperatingSystem"
Write-Host "Architecture:     $Architecture"
Write-Host ""
Write-Host "Generated files:"
Write-Host "  TXT : $TextFile"
Write-Host "  JSON: $JsonFile"
Write-Host "  HTML: $HtmlFile"
Write-Host ""
