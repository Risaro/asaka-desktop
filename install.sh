#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -Eeuo pipefail
export LC_ALL=C
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$ROOT/lib/common.sh"

usage() {
  cat <<'HELP'
ASAKA Desktop / Arch Linux x86_64
  bash install.sh [options]        Install packages and apply the profile
  --check                          Check targets against local pacman sync DBs
  --dry-run                        Print the plan, no sudo or writes
  --with-klassy                    Review and build Klassy from AUR if absent
  --profile-only                   Configure packages already installed
  --no-login                       Do not configure SDDM or the boot target
  --performance                    No KWin blur, opaque terminal/panel theme
  --amd | --no-amd                 Force or skip AMD firmware and RADV
  --help                           Show this help
Run as your regular user after booting the installed Arch system.
HELP
}
mode=install amd=auto login=1 perf=0 klassy=0 profile=0
while (( $# )); do
  case $1 in
    --help|-h) usage; exit 0 ;;
    --check) [[ $mode == install ]] || die 'Choose one mode'; mode=check ;;
    --dry-run) [[ $mode == install ]] || die 'Choose one mode'; mode=dry ;;
    --with-klassy) klassy=1 ;;
    --profile-only) profile=1; login=0 ;;
    --no-login) login=0 ;;
    --performance) perf=1 ;;
    --amd) amd=yes ;;
    --no-amd) amd=no ;;
    *) die "Unknown option: $1 (see --help)" ;;
  esac
  shift
done
if [[ $mode != dry ]]; then require_arch; fi

packages=()
load_packages() { local p; while read -r p; do [[ -z $p || $p == \#* ]] || packages+=("$p"); done < "$ROOT/packages/$1.txt"; }
load_packages base
if [[ $amd == yes ]] || { [[ $amd == auto ]] && has_amd_gpu; }; then
  load_packages amd
  info 'AMD display adapter profile selected (Mesa/RADV + firmware)'
fi
if (( klassy && !profile )) && ! command -v git >/dev/null; then load_packages klassy-build; fi

version_of() {
  local where=$1 package=$2 value
  if [[ $where == installed ]]; then
    value=$(pacman -Q "$package") || return
    printf '%s\n' "${value#* }"
  else
    value=$(pacman -Si "$package") || return
    awk -F ' *: *' '$1=="Version" {print $2; exit}' <<< "$value"
  fi
}
version_between() {
  local v
  v=$(version_of "$1" "$2") || return
  [[ -n $v ]] || die "No version for $2"
  (( $(vercmp "$v" "$3") >= 0 )) || die "$2 $v < $3"
  if [[ -n ${4:-} ]]; then
    (( $(vercmp "$v" "$4") < 0 )) || die "$2 $v is outside the supported major version"
  fi
  info "$2 $v"
}
check_versions() {
  version_between "$1" plasma-desktop 6.6 7
  version_between "$1" plasma-workspace 6.6 7
  version_between "$1" kwin 6.6 7
  version_between "$1" ghostty 1.4
}
if [[ $mode == dry ]]; then
  info "Packages: ${packages[*]}"
  (( !profile )) || info 'Only user settings will be written'
  (( !login )) || info 'Configure SDDM if no other display manager owns the service'
  (( !perf )) || info 'Performance profile: no blur, opaque terminals and panel'
  (( !klassy )) || info 'Klassy: AUR build only after review'
  info "Settings: $CONFIG_HOME | $DATA_HOME | $ZRC"
  info "Backups: $STATE_DIR"
  exit 0
fi
if [[ $mode == check ]]; then
  if (( profile )); then
    pacman -Q "${packages[@]}"
    check_versions installed
  else
    for p in "${packages[@]}"; do pacman -Si "$p" >/dev/null || die "Not in local sync DBs: $p (check [extra] and mirrors)"; done
    check_versions sync
    pacman -Sp --needed --print-format '%n %v' "${packages[@]}"
  fi
  if (( klassy )); then
    if pacman -Q klassy; then :
    elif command -v git >/dev/null; then git ls-remote --exit-code "$AUR_URL" HEAD
    else info 'Klassy AUR target will be checked when Git is installed'; fi
  fi
  exit 0
fi

require_user
require_offline_desktop
lock_state
ensure_no_pending
if (( profile )); then
  pacman -Q "${packages[@]}" >/dev/null || die 'Some required packages are not installed'
else
  need sudo
  info "Installing: ${packages[*]}"
  sudo pacman -Syu --needed "${packages[@]}"
fi
check_versions installed
for tool in kwriteconfig6 kreadconfig6 ghostty zsh starship fastfetch; do need "$tool"; done
session=/usr/share/wayland-sessions/plasma.desktop
if [[ ! -f $session ]]; then
  session=$(pacman -Ql plasma-workspace | awk '$2 ~ /\/wayland-sessions\/plasma[^/]*\.desktop$/ && !found++ {print $2}')
fi
[[ -n $session && -f $session ]] || die 'Plasma Wayland session file not found'

if (( klassy )) && ! pacman -Q klassy >/dev/null 2>&1; then
  (( !profile )) || die 'Install Klassy first, or omit --with-klassy with --profile-only'
  source "$ROOT/lib/klassy.sh"
  install_klassy
fi
decoration=org.kde.breeze
if pacman -Q klassy >/dev/null 2>&1; then
  plugin=$(pacman -Ql klassy | awk '$2 ~ /\/org\.kde\.klassy\.so$/ && !found++ {print $2}')
  if [[ -n $plugin && -f $plugin ]] && links=$(ldd -r -- "$plugin" 2>&1) \
      && [[ $links != *'not found'* && $links != *'undefined symbol'* ]]; then
    decoration=org.kde.klassy
  elif (( klassy )); then
    die 'Klassy is present but its KWin plugin did not pass the library check. Rebuild Klassy, or use Breeze without --with-klassy.'
  else
    info 'Klassy did not pass the library check; keeping Breeze'
  fi
fi
begin_tx
source "$ROOT/lib/profile.sh"
stage_profile "$perf" "$decoration"
commit_files
if (( login )); then configure_login; fi
set_status complete
info "Applied. Restore point: ${TX##*/}"
info 'On the login screen choose Plasma (Wayland). To start after a fresh install: sudo reboot'
