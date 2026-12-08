
#!/usr/bin/env bash

# ============================================================
# HARDWARE INVENTORY SCRIPT
# Lenovo ThinkCentre - Ubuntu Linux
#
# Collects:
#   1. Computer manufacturer and model
#   2. Motherboard manufacturer and model
#   3. BIOS information
#   4. CPU specifications and capabilities
#   5. RAM capacity and installed modules
#   6. Network interfaces and hardware information
#   7. Storage devices
#   8. Filesystem disk usage
#   9. Operating system and kernel
#
# Usage:
#   chmod +x hardware-inventory.sh
#   ./hardware-inventory.sh
#
# Save report:
#   ./hardware-inventory.sh 2>&1 | tee hardware-inventory.txt
# ============================================================


# ============================================================
# REPORT GENERATION WRAPPER
# Captures the complete script output and generates:
# TXT, JSON and HTML reports.
# ============================================================

if [[ "${INVENTORY_CAPTURE:-0}" != "1" ]]; then

    export INVENTORY_CAPTURE=1

    REPORT_DIR="$PWD"
    TEMP_REPORT=$(mktemp)

    # Run this script and capture all output
    bash "$0" "$@" > "$TEMP_REPORT" 2>&1
    SCRIPT_STATUS=$?

    # Display captured output in terminal
    cat "$TEMP_REPORT"

    # Generate TXT, JSON and HTML reports
    python3 - "$TEMP_REPORT" "$REPORT_DIR" <<'PYTHON'
import sys
import json
import html
import socket
import platform
from pathlib import Path
from datetime import datetime

source = Path(sys.argv[1])
output_dir = Path(sys.argv[2])

report_text = source.read_text(errors="replace")

timestamp = datetime.now().astimezone().isoformat()

# 1. Plain text report
txt_file = output_dir / "hardware-inventory.txt"
txt_file.write_text(report_text)

# 2. JSON report
json_file = output_dir / "hardware-inventory.json"

data = {
    "generated_at": timestamp,
    "hostname": socket.gethostname(),
    "system": platform.system(),
    "architecture": platform.machine(),
    "report": report_text
}

json_file.write_text(
    json.dumps(data, indent=4, ensure_ascii=False)
)


# 3. HTML report
html_file = output_dir / "hardware-inventory.html"

hostname = socket.gethostname()
architecture = platform.machine()
operating_system = platform.system()

# ------------------------------------------------------------
# Split the terminal report into individual sections.
# Sections are identified by the ===== heading separators.
# ------------------------------------------------------------

lines = report_text.splitlines()
markers = []

for i in range(len(lines) - 2):
    first = lines[i].strip()
    heading = lines[i + 1].strip()
    last = lines[i + 2].strip()

    if (
        len(first) >= 10
        and set(first) == {"="}
        and heading
        and len(last) >= 10
        and set(last) == {"="}
    ):
        markers.append((i, heading, i + 3))

sections = []

if markers:
    # Preserve any text appearing before the first section.
    intro = "\n".join(lines[:markers[0][0]]).strip()

    if intro:
        sections.append({
            "title": "Introduction",
            "content": intro
        })

    for index, marker in enumerate(markers):
        start, title, content_start = marker

        if index + 1 < len(markers):
            end = markers[index + 1][0]
        else:
            end = len(lines)

        content = "\n".join(lines[content_start:end]).strip()

        sections.append({
            "title": title,
            "content": content
        })
else:
    sections.append({
        "title": "Hardware Inventory",
        "content": report_text
    })

# ------------------------------------------------------------
# Generate navigation links and section content.
# ------------------------------------------------------------

navigation_html = []
sections_html = []

for index, section in enumerate(sections, start=1):
    section_id = f"section-{index}"
    safe_title = html.escape(section["title"])
    safe_content = html.escape(section["content"])

    navigation_html.append(
        f"""
        <a class="nav-link" href="#{section_id}">
            <span class="nav-number">{index:02d}</span>
            <span>{safe_title}</span>
        </a>
        """
    )

    sections_html.append(
        f"""
        <section class="report-section" id="{section_id}">
            <div class="section-heading">
                <span class="section-number">SECTION {index:02d}</span>
                <h2>{safe_title}</h2>
            </div>

            <pre>{safe_content}</pre>

            <a class="back-to-top" href="#top">
                ↑ Back to top
            </a>
        </section>
        """
    )

navigation = "\n".join(navigation_html)
section_content = "\n".join(sections_html)

# ------------------------------------------------------------
# HTML document
# ------------------------------------------------------------

html_content = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">

<title>Hardware Inventory - {html.escape(hostname)}</title>

<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>

<link href="https://fonts.googleapis.com/css2?family=Fira+Code:wght@400;500;600&family=Fira+Sans:wght@400;500;600;700&display=swap" rel="stylesheet">

<style>

/* ==========================================================
   THEME
   ========================================================== */

:root {{
    --background: #111318;
    --sidebar: #171a21;
    --panel: #1c2029;
    --panel-light: #242a35;

    --border: #303744;

    --text: #e2e6ed;
    --text-muted: #929baa;

    --accent: #70a5ff;
    --accent-hover: #9bbfff;

    --code-background: #11151c;

    --radius: 10px;
}}

/* ==========================================================
   GLOBAL
   ========================================================== */

* {{
    box-sizing: border-box;
    scroll-behavior: smooth;
}}

html {{
    scroll-padding-top: 30px;
}}

body {{
    margin: 0;
    background: var(--background);
    color: var(--text);

    font-family: 'Fira Sans', sans-serif;
    font-size: 15px;
    line-height: 1.6;
}}

a {{
    color: inherit;
    text-decoration: none;
}}

/* ==========================================================
   HEADER
   ========================================================== */

.top-header {{
    position: sticky;
    top: 0;
    z-index: 100;

    display: flex;
    align-items: center;
    justify-content: space-between;

    padding: 18px 30px;

    background: rgba(23, 26, 33, 0.96);
    border-bottom: 1px solid var(--border);
    backdrop-filter: blur(12px);
}}

.header-title {{
    font-size: 18px;
    font-weight: 700;
    letter-spacing: 0.3px;
}}

.header-subtitle {{
    color: var(--text-muted);
    font-size: 12px;
    margin-top: 2px;
}}

.header-label {{
    color: var(--accent);
    font-family: 'Fira Code', monospace;
    font-size: 11px;
    letter-spacing: 1px;
}}

/* ==========================================================
   MAIN LAYOUT
   ========================================================== */

.layout {{
    display: flex;
    align-items: flex-start;
    min-height: calc(100vh - 70px);
}}

/* ==========================================================
   SIDEBAR NAVIGATION
   ========================================================== */

.sidebar {{
    position: sticky;
    top: 71px;

    width: 290px;
    min-width: 290px;
    height: calc(100vh - 71px);

    overflow-y: auto;

    padding: 28px 18px;

    background: var(--sidebar);
    border-right: 1px solid var(--border);
}}

.sidebar-heading {{
    color: var(--text-muted);
    font-size: 11px;
    font-weight: 700;
    letter-spacing: 1.5px;
    text-transform: uppercase;

    padding: 0 12px;
    margin-bottom: 15px;
}}

.nav-link {{
    display: flex;
    align-items: flex-start;
    gap: 12px;

    padding: 10px 12px;
    margin-bottom: 4px;

    border-radius: 7px;
    border: 1px solid transparent;

    color: var(--text-muted);
    font-size: 13px;
    line-height: 1.4;

    transition: all 0.2s ease;
}}

.nav-link:hover {{
    background: var(--panel-light);
    color: var(--text);
}}

.nav-link.active {{
    background: rgba(112, 165, 255, 0.12);
    border-color: rgba(112, 165, 255, 0.25);
    color: var(--accent-hover);
}}

.nav-number {{
    flex-shrink: 0;

    color: var(--accent);
    font-family: 'Fira Code', monospace;
    font-size: 11px;
    padding-top: 1px;
}}

/* ==========================================================
   REPORT CONTENT
   ========================================================== */

.content {{
    flex: 1;
    min-width: 0;
    max-width: 1250px;

    padding: 35px 45px;
}}

.page-heading {{
    margin-bottom: 25px;
}}

.page-heading h1 {{
    margin: 0 0 8px;
    font-size: 28px;
    font-weight: 700;
}}

.page-heading p {{
    margin: 0;
    color: var(--text-muted);
}}

/* ==========================================================
   METADATA
   ========================================================== */

.metadata {{
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(180px, 1fr));
    gap: 12px;

    margin-bottom: 35px;
}}

.metadata-card {{
    padding: 16px 18px;

    background: var(--panel);
    border: 1px solid var(--border);
    border-radius: var(--radius);
}}

.metadata-label {{
    color: var(--text-muted);
    font-size: 11px;
    font-weight: 600;
    letter-spacing: 1px;
    text-transform: uppercase;
}}

.metadata-value {{
    margin-top: 6px;
    font-size: 14px;
    font-weight: 600;
    overflow-wrap: anywhere;
}}

/* ==========================================================
   SECTIONS
   ========================================================== */

.report-section {{
    margin-bottom: 30px;
    padding: 24px;

    background: var(--panel);
    border: 1px solid var(--border);
    border-radius: var(--radius);

    scroll-margin-top: 95px;
    transition: border-color 0.2s ease;
}}

.report-section:target {{
    border-color: var(--accent);
    box-shadow: 0 0 0 1px rgba(112, 165, 255, 0.12);
}}

.section-heading {{
    display: flex;
    align-items: center;
    gap: 14px;

    padding-bottom: 16px;
    margin-bottom: 18px;

    border-bottom: 1px solid var(--border);
}}

.section-heading h2 {{
    margin: 0;
    font-size: 19px;
    font-weight: 600;
}}

.section-number {{
    flex-shrink: 0;

    padding: 4px 8px;

    color: var(--accent);
    background: rgba(112, 165, 255, 0.10);
    border-radius: 5px;

    font-family: 'Fira Code', monospace;
    font-size: 10px;
    font-weight: 600;
    letter-spacing: 0.5px;
}}

/* ==========================================================
   TERMINAL OUTPUT
   ========================================================== */

pre {{
    margin: 0;
    padding: 20px;

    overflow-x: auto;

    background: var(--code-background);
    border: 1px solid var(--border);
    border-radius: 7px;

    color: #cbd5e1;

    font-family: 'Fira Code', monospace;
    font-size: 12px;
    line-height: 1.75;

    white-space: pre-wrap;
    overflow-wrap: anywhere;
}}

.back-to-top {{
    display: inline-block;
    margin-top: 18px;

    color: var(--text-muted);
    font-size: 12px;

    transition: color 0.2s ease;
}}

.back-to-top:hover {{
    color: var(--accent);
}}

/* ==========================================================
   FOOTER
   ========================================================== */

.footer {{
    padding: 25px 0;
    color: var(--text-muted);
    font-size: 12px;
    text-align: center;
}}

/* ==========================================================
   RESPONSIVE
   ========================================================== */

@media (max-width: 900px) {{

    .layout {{
        display: block;
    }}

    .sidebar {{
        position: relative;
        top: 0;

        width: 100%;
        height: auto;
        min-width: 0;

        border-right: none;
        border-bottom: 1px solid var(--border);
    }}

    .sidebar nav {{
        display: grid;
        grid-template-columns: repeat(auto-fit, minmax(210px, 1fr));
        gap: 4px;
    }}

    .content {{
        padding: 25px 20px;
    }}
}}

@media (max-width: 500px) {{

    .top-header {{
        padding: 15px 18px;
    }}

    .header-label {{
        display: none;
    }}

    .content {{
        padding: 20px 12px;
    }}

    .report-section {{
        padding: 15px;
    }}

    .section-heading {{
        align-items: flex-start;
        flex-direction: column;
        gap: 8px;
    }}

    pre {{
        font-size: 11px;
        padding: 14px;
    }}
}}

/* ==========================================================
   PRINT
   ========================================================== */

@media print {{

    body {{
        background: white;
        color: black;
    }}

    .top-header,
    .sidebar,
    .back-to-top {{
        display: none;
    }}

    .layout {{
        display: block;
    }}

    .content {{
        max-width: none;
        padding: 0;
    }}

    .report-section,
    .metadata-card {{
        background: white;
        color: black;
        border: 1px solid #ccc;
        break-inside: avoid;
    }}

    pre {{
        background: #f5f5f5;
        color: black;
        white-space: pre-wrap;
    }}

    .metadata-label,
    .footer {{
        color: #555;
    }}
}}

</style>
</head>

<body id="top">

<header class="top-header">
    <div>
        <div class="header-title">Hardware Inventory</div>
        <div class="header-subtitle">
            System hardware and configuration report
        </div>
    </div>

    <div class="header-label">SYSTEM REPORT</div>
</header>

<div class="layout">

    <aside class="sidebar">

        <div class="sidebar-heading">Report Index</div>

        <nav id="report-navigation">
            {navigation}
        </nav>

    </aside>

    <main class="content">

        <div class="page-heading">
            <h1>Hardware Inventory</h1>
            <p>Complete hardware and system information</p>
        </div>

        <div class="metadata">

            <div class="metadata-card">
                <div class="metadata-label">Computer</div>
                <div class="metadata-value">
                    {html.escape(hostname)}
                </div>
            </div>

            <div class="metadata-card">
                <div class="metadata-label">Operating System</div>
                <div class="metadata-value">
                    {html.escape(operating_system)}
                </div>
            </div>

            <div class="metadata-card">
                <div class="metadata-label">Architecture</div>
                <div class="metadata-value">
                    {html.escape(architecture)}
                </div>
            </div>

            <div class="metadata-card">
                <div class="metadata-label">Generated</div>
                <div class="metadata-value">
                    {html.escape(timestamp)}
                </div>
            </div>

        </div>

        {section_content}

        <footer class="footer">
            Generated by hardware-inventory.sh
        </footer>

    </main>

</div>

<script>
/* Highlight the navigation entry for the section in view. */

const sections = document.querySelectorAll('.report-section');
const navLinks = document.querySelectorAll('.nav-link');

const observer = new IntersectionObserver((entries) => {{
    entries.forEach(entry => {{
        if (entry.isIntersecting) {{
            navLinks.forEach(link => {{
                link.classList.toggle(
                    'active',
                    link.getAttribute('href') === '#' + entry.target.id
                );
            }});
        }}
    }});
}}, {{
    rootMargin: '-15% 0px -70% 0px'
}});

sections.forEach(section => observer.observe(section));
</script>

</body>
</html>
"""

html_file.write_text(html_content, encoding="utf-8")

print(f"HTML: {html_file}")


print()
print("============================================================")
print(" REPORT FILES CREATED")
print("============================================================")
print(f"TXT : {txt_file}")
print(f"JSON: {json_file}")
print(f"HTML: {html_file}")
print()

PYTHON

    rm -f "$TEMP_REPORT"

    exit "$SCRIPT_STATUS"
fi


set -u

section() {
    echo
    echo "============================================================"
    echo " $1"
    echo "============================================================"
}

# ------------------------------------------------------------
section "1. COMPUTER MANUFACTURER AND MODEL"

echo "Manufacturer:"
sudo dmidecode -s system-manufacturer

echo
echo "Product name / model:"
sudo dmidecode -s system-product-name

echo
echo "System version:"
sudo dmidecode -s system-version

echo
echo "System family:"
sudo dmidecode -s system-family

# ------------------------------------------------------------
section "2. MOTHERBOARD INFORMATION"

echo "Motherboard manufacturer:"
sudo dmidecode -s baseboard-manufacturer

echo
echo "Motherboard product / model:"
sudo dmidecode -s baseboard-product-name

echo
echo "Motherboard version:"
sudo dmidecode -s baseboard-version

# ------------------------------------------------------------
section "3. BIOS INFORMATION"

echo "BIOS manufacturer:"
sudo dmidecode -s bios-vendor

echo
echo "BIOS version:"
sudo dmidecode -s bios-version

echo
echo "BIOS release date:"
sudo dmidecode -s bios-release-date

# ------------------------------------------------------------
section "4. OPERATING SYSTEM INFORMATION"

echo "Operating system:"
cat /etc/os-release

echo
echo "Kernel:"
uname -a

echo
echo "System architecture:"
uname -m

# ------------------------------------------------------------
section "5. CPU INFORMATION"

echo "CPU model, processor count and CPU flags:"
lscpu | grep -E 'Model name|CPU\(s\)|Flags'

echo
echo "CPU details:"
lscpu

# ------------------------------------------------------------
section "6. MEMORY OVERVIEW"

echo "Current RAM and swap usage:"
free -h

# ------------------------------------------------------------
section "7. MAXIMUM MEMORY CAPACITY"

# SMBIOS Type 16: physical memory array capacity
echo "Physical memory array information:"
sudo dmidecode --type 16

# ------------------------------------------------------------
section "8. INSTALLED MEMORY MODULES"

# SMBIOS Type 17: individual RAM module information
echo "Installed RAM module details:"
sudo dmidecode --type 17 |
    grep -E 'Locator:|Size:|Type:|Speed:|Configured Memory Speed:|Manufacturer:|Part Number:'

# ------------------------------------------------------------
section "9. MEMORY HARDWARE DETAILS"

echo "Detailed memory hardware information:"
if command -v lshw >/dev/null 2>&1; then
    sudo lshw -class memory
else
    echo "lshw is not installed."
fi

# ------------------------------------------------------------
section "10. NETWORK HARDWARE"

echo "Network interfaces and hardware addresses:"
ip -br link

echo
echo "Network interface IP addresses:"
ip -br address

echo
echo "Network interface details:"
if command -v lshw >/dev/null 2>&1; then
    sudo lshw -class network
fi

echo
echo "Network drivers:"
for interface in /sys/class/net/*; do
    name=$(basename "$interface")

    if [ "$name" = "lo" ]; then
        continue
    fi

    echo
    echo "Interface: $name"

    if [ -e "$interface/device/driver" ]; then
        readlink -f "$interface/device/driver"
    else
        echo "Driver information unavailable."
    fi

    if [ -e "$interface/device" ]; then
        echo "Hardware vendor/device IDs:"
        cat "$interface/device/vendor" 2>/dev/null || true
        cat "$interface/device/device" 2>/dev/null || true
    fi
done

echo
echo "Network connection status:"
if command -v nmcli >/dev/null 2>&1; then
    nmcli device status
else
    echo "NetworkManager CLI (nmcli) not installed."
fi

# ------------------------------------------------------------
section "11. STORAGE DEVICES"

echo "Block devices, capacity, filesystem and device type:"
lsblk -o NAME,MODEL,SIZE,TYPE,TRAN,ROTA,FSTYPE,MOUNTPOINTS

echo
echo "Detailed disk hardware information:"
if command -v lshw >/dev/null 2>&1; then
    sudo lshw -class disk -class storage
fi

echo
echo "Disk identifiers:"
sudo fdisk -l

# ROTA=0 generally indicates SSD/flash storage.
# ROTA=1 generally indicates rotational HDD storage.

# ------------------------------------------------------------
section "12. FILESYSTEM DISK SPACE"

echo "Root filesystem:"
df -h /

echo
echo "All mounted filesystems:"
df -h

# ------------------------------------------------------------
section "13. INVENTORY COMPLETE"

echo "Hardware inventory finished."
echo "Report date: $(date)"
echo
