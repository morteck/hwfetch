#!/usr/bin/env bash

########################################################################
# hwfetch - A hardware-focused system summary for Linux machines       #
# Written by Mikael Todd                                               #
# Github: https://github.com/morteck                                   #
# Licensed under the GNU GENERAL PUBLIC LICENSE - GPL v3               # 
# Copyright 2026 Mikael Todd                                           #    
########################################################################

# Works unprivileged. View extra details (DIMMs, etc) with sudo.

set -uo pipefail

VERSION="0.1.0"
DMI=/sys/class/dmi/id
NOTES=()

# ---------- output helpers ----------
if [[ -t 1 && -z "${NO_COLOR:-}" && "${1:-}" != "--plain" ]]; then
  C_H=$'\e[1;36m'; C_K=$'\e[0;33m'; C_D=$'\e[2m'; C_R=$'\e[0m'
else
  C_H=''; C_K=''; C_D=''; C_R=''
fi

have()    { command -v "$1" >/dev/null 2>&1; }
note()    { NOTES+=("$1"); }
section() { printf '\n%s== %s ==%s\n' "$C_H" "$1" "$C_R"; }
row()     { printf '  %s%-12s%s %s\n' "$C_K" "$1" "$C_R" "${2:-n/a}"; }
kv()      { [[ $1 =~ (^|\ )$2=\"([^\"]*)\" ]] && printf '%s' "${BASH_REMATCH[2]}"; }

# Read a DMI field, discarding OEM placeholder junk
dmi() {
  local v
  [[ -r $DMI/$1 ]] || { echo "n/a"; return; }
  v=$(tr -s ' ' < "$DMI/$1")
  case "${v,,}" in
    ''|*"o.e.m."*|"default string"|"none"|"not specified") echo "n/a" ;;
    *) echo "$v" ;;
  esac
}

usage() {
  cat <<EOF
hwfetch $VERSION - hardware summary
  --plain   disable colors (also honors NO_COLOR)
  --help    show this help
EOF
  exit 0
}
[[ "${1:-}" == "--help" || "${1:-}" == "-h" ]] && usage

# ---------- sections ----------
show_header() {
  printf '%s%s@%s%s\n' "$C_H" "${USER:-morteck}" "$(hostname)" "$C_R"
  row "OS"     "$(. /etc/os-release 2>/dev/null && echo "${PRETTY_NAME:-n/a}")"
  row "Kernel" "$(uname -r)"
  row "Uptime" "$(uptime -p 2>/dev/null | sed 's/^up //')"
}

show_board() {
  section "Board / Firmware"
  row "Vendor"  "$(dmi board_vendor)"
  row "Board"   "$(dmi board_name) $(dmi board_version)"
  row "System"  "$(dmi sys_vendor) $(dmi product_name)"
  row "BIOS"    "$(dmi bios_vendor) $(dmi bios_version) ($(dmi bios_date))"
  [[ -d /sys/firmware/efi ]] && row "Boot mode" "UEFI" || row "Boot mode" "Legacy BIOS"
}

show_cpu() {
  section "CPU"
  have lscpu || { row "CPU" "lscpu missing"; return; }
  local l; l=$(lscpu)
  f() { awk -F: -v k="$1" '$1==k {gsub(/^[ \t]+/,"",$2); print $2; exit}' <<<"$l"; }
  row "Model"   "$(f 'Model name')"
  row "Sockets" "$(f 'Socket(s)')"
  row "Cores"   "$(f 'Core(s) per socket') cores / $(f 'CPU(s)') threads"
  local max; max=$(f 'CPU max MHz')
  [[ -n $max ]] && row "Max clock" "${max%.*} MHz"
  row "Virt"    "$(f 'Virtualization')"
}

show_memory() {
  section "Memory"
  row "RAM"  "$(free -h | awk '/^Mem:/  {printf "%s used / %s total", $3, $2}')"
  row "Swap" "$(free -h | awk '/^Swap:/ {printf "%s used / %s total", $3, $2}')"
  if [[ $EUID -eq 0 ]] && have dmidecode; then
    dmidecode -t memory 2>/dev/null | awk -F': ' '
      /^\tSize:/          { size=$2 }
      /^\tLocator:/       { loc=$2 }
      /^\tType:/          { type=$2 }
      /^\tConfigured Memory Speed:/ { spd=$2 }
      /^\tManufacturer:/  { if (size !~ /No Module/) printf "  %-12s %s %s @ %s (%s)\n", loc, size, type, spd, $2 }'
  else
    note "Run with sudo for per-DIMM details (size, type, speed, populated slots)."
  fi
}

show_gpu() {
  section "GPU"
  have lspci || { row "GPU" "lspci missing (install pciutils)"; return; }
  local found=0 slot rest drv
  while read -r slot rest; do
    found=1
    drv=$(lspci -ks "$slot" | awk -F': ' '/Kernel driver in use/ {print $2}')
    row "Device" "${rest#*: }"
    row "Driver" "${drv:-none loaded}"
  done < <(lspci -nn -d ::0300; lspci -nn -d ::0302; lspci -nn -d ::0380)
  (( found )) || row "GPU" "none detected"
  if have nvidia-smi; then
    nvidia-smi --query-gpu=memory.total,temperature.gpu --format=csv,noheader 2>/dev/null \
      | while IFS=, read -r vram temp; do row "NVIDIA" "${vram# } VRAM, ${temp# }°C"; done
  fi
}

show_storage() {
  section "Storage"
  have lsblk || { row "Drives" "lsblk missing"; return; }
  local line name size rota tran model type
  while read -r line; do
    name=$(kv "$line" NAME)
    [[ $name == zram* ]] && continue
    size=$(kv "$line" SIZE);  rota=$(kv "$line" ROTA)
    tran=$(kv "$line" TRAN);  model=$(kv "$line" MODEL)
    if   [[ $name == nvme* ]]; then type="NVMe"
    elif [[ $tran == usb ]];   then type="USB"
    elif [[ $rota == 1 ]];     then type="HDD"
    else type="SSD"; fi
    printf '  %s%-10s%s %-6s %-5s %s\n' "$C_K" "/dev/$name" "$C_R" "$size" "$type" "${model:-unknown}"
  done < <(lsblk -dn -P -e 7,11 -o NAME,SIZE,ROTA,TRAN,MODEL)

  printf '\n  %sMounted filesystems%s\n' "$C_D" "$C_R"
  df -hT -x tmpfs -x devtmpfs -x squashfs -x overlay -x efivarfs 2>/dev/null \
    | awk 'NR>1 {printf "  %-22s %-7s %5s / %-5s (%s) %s\n", $1, $2, $4, $3, $6, $7}'
}

show_network() {
  section "Network"
  if have lspci; then
    { lspci -nn -d ::0200; lspci -nn -d ::0280; } | while read -r _ rest; do row "NIC" "${rest#*: }"; done
  fi
  ip -br -4 addr 2>/dev/null | awk '$1!="lo" {printf "  %-12s %-8s %s\n", $1, $2, $3}'
}

show_usb() {
  section "USB Devices"
  if have lsusb; then
    lsusb | grep -v 'root hub' | sed -E 's/^Bus ([0-9]+) Device ([0-9]+): ID /  \1:\2  /' \
      | grep . || row "USB" "no external devices"
  else
    row "USB" "lsusb missing (install usbutils)"
  fi
}

show_notes() {
  (( ${#NOTES[@]} )) || return
  section "Notes"
  printf '  %s- %s%s\n' "$C_D" "${NOTES[@]}" "$C_R"
}

# ---------- main ----------
show_header
show_board
show_cpu
show_memory
show_gpu
show_storage
show_network
show_usb
show_notes
