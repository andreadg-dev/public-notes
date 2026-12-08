# Hardware inventory scripts

These scripts collect a local computer’s hardware and system details, including its manufacturer and model, motherboard and firmware, CPU, memory, network interfaces, storage devices, and disk usage. They print the results and save reports as `hardware-inventory.txt`, `hardware-inventory.json`, and `hardware-inventory.html` in the current working directory.

## PowerShell

[Download the PowerShell script](https://mynotes.deegeedev.eu/scripts/hardware-inventory.ps1)

The PowerShell script supports Windows, Linux, and macOS and requires PowerShell 7 or later. Run it with:

```powershell
pwsh ./hardware-inventory.ps1
```

## Bash (`.sh`)

[Download the Bash script](https://mynotes.deegeedev.eu/scripts/hardware-inventory.sh)

The Bash script is intended for Ubuntu/Linux. It collects hardware and system details and uses Python 3 to generate the text, JSON, and HTML reports. Some details may require `sudo` or optional tools such as `dmidecode` and `lshw`.

Run it with:

```bash
chmod +x hardware-inventory.sh
./hardware-inventory.sh
```
