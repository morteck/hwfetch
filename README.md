# hwfetch

A zero-bloat, hardware-focused system summary script for Linux machines (`v0.2.0`).

## Features

- **Board & Firmware:** Vendor, board model (filtering OEM placeholder strings like `n/a`), system product, BIOS details, and UEFI vs. Legacy BIOS detection.
- **CPU:** Model name, socket count, core/thread layout, max clock, and virtualization support.
- **Memory:** RAM and swap usage, plus per-DIMM size, type, speed, manufacturer, and bank/slot details when run with `sudo`.
- **GPU:** Display/3D/compute PCI devices, active kernel drivers, and `nvidia-smi` VRAM/temperature when available.
- **Storage:** Block devices (`NVMe`, `USB`, `HDD`, `SSD`) with rolled-up mountpoints (`—` when unmounted), mounted filesystem usage, and warnings when any mount reaches `DISK_WARN` (`90%` by default).
- **Network:** PCI network controllers and active IPv4 addresses.
- **USB Devices:** Connected non-root-hub USB devices.

## Dependencies

- **Core:** `awk`, `sed`, `grep`, `free`, `uname`, `uptime`, `ip`, `df`, `lsblk` `util-linux`, `procps-ng`, `iproute2`, `coreutils`.
- **Optional:**
  - `pciutils` (`lspci`) for GPU and NIC hardware listings
  - `usbutils` (`lsusb`) for USB device listings
  - `dmidecode` (with `sudo`) for per-DIMM memory details

## Usage

```bash
./hwfetch
./hwfetch --plain
./hwfetch --help
sudo ./hwfetch
```

#### Dealing with my NVIDIA card was a headache so here's a pro-tip: 

If your linux machine is running with an NVIDIA GPU you'll need to install the `nvidia-smi` package to see VRAM and temperatures. 

--- 
