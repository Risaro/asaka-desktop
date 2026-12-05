#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -Eeuo pipefail
export LC_ALL=C
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$ROOT/lib/common.sh"
require_arch
info "Session: ${XDG_SESSION_TYPE:-unknown}; desktop: ${XDG_CURRENT_DESKTOP:-unknown}"
if [[ ${XDG_SESSION_TYPE:-} != wayland ]]; then info 'Run again from a terminal inside Plasma Wayland to verify the session'; fi
for package in plasma-workspace kwin ghostty klassy yakuake mesa linux-firmware-amdgpu vulkan-radeon; do
  pacman -Q "$package" 2>/dev/null || info "$package not installed"
done
for device in /sys/bus/pci/devices/*; do
  [[ -r $device/vendor && -r $device/class ]] || continue
  read -r vendor < "$device/vendor"
  read -r class < "$device/class"
  [[ $vendor == 0x1002 && $class == 0x03* ]] || continue
  if [[ -L $device/driver ]]; then driver=$(basename -- "$(readlink -- "$device/driver")"); else driver='none'; fi
  info "AMD GPU ${device##*/}: driver=$driver (RX 580 expects amdgpu)"
done
if command -v kreadconfig6 >/dev/null; then
  info "KWin decoration: $(kreadconfig6 --file "$CONFIG_HOME/kwinrc" --group org.kde.kdecoration2 --key library --default built-in)"
  info "KWin blur config: $(kreadconfig6 --file "$CONFIG_HOME/kwinrc" --group Plugins --key blurEnabled --default default)"
  info "Plasma style: $(kreadconfig6 --file "$CONFIG_HOME/plasmarc" --group Theme --key name --default default)"
fi
if command -v vulkaninfo >/dev/null; then
  vulkaninfo --summary || info 'vulkaninfo failed (see output)'
else
  info 'Optional: sudo pacman -S --needed vulkan-tools'
fi
