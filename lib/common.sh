# shellcheck shell=bash
# SPDX-License-Identifier: MIT
CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}
DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/asaka-desktop
ZRC=${ZDOTDIR:-$HOME}/.zshrc
# Read by install.sh and lib/klassy.sh.
# shellcheck disable=SC2034
AUR_URL=https://aur.archlinux.org/klassy.git

info() { printf '[asaka] %s\n' "$*"; }
die() { printf '[asaka] ERROR: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null || die "Command not found: $1"; }

require_arch() {
  [[ -r /etc/os-release ]] || die 'Missing /etc/os-release'
  ( . /etc/os-release; [[ ${ID:-} == arch ]] ) || die 'Run on installed Arch Linux'
  [[ $(uname -m) == x86_64 ]] || die 'Requires x86_64'
  [[ ! -e /run/archiso/bootmnt ]] || die 'Boot the installed system first'
  need pacman; need vercmp
}
require_user() {
  (( EUID != 0 )) || die 'Run as your regular user, without sudo in front of the script'
  local p
  for p in "$CONFIG_HOME" "$DATA_HOME" "$STATE_DIR" "$ZRC"; do
    [[ $p == /* && $p != *$'\n'* && $p != *$'\r'* ]] || die "Unsupported path: $p"
  done
}
require_offline_desktop() {
  local p
  for p in plasmashell kwin_wayland kwin_x11 yakuake konsole ghostty; do
    if pgrep -u "$EUID" -x "$p" >/dev/null; then
      die "Exit $p and log out of KDE, then run this from a TTY"
    fi
  done
}
has_amd_gpu() {
  local device vendor class
  for device in /sys/bus/pci/devices/*; do
    [[ -r $device/vendor && -r $device/class ]] || continue
    read -r vendor < "$device/vendor"
    read -r class < "$device/class"
    if [[ $vendor == 0x1002 && $class == 0x03* ]]; then return 0; fi
  done
  return 1
}
lock_state() {
  umask 077
  mkdir -p -- "$STATE_DIR/transactions"
  exec 9>"$STATE_DIR/lock"
  flock -n 9 || die 'Another ASAKA operation is running'
}
latest_tx() {
  local d status
  local -a candidates=("$STATE_DIR"/transactions/*)
  local i
  for (( i=${#candidates[@]}-1; i>=0; i-- )); do
    d=${candidates[i]}
    [[ -f $d/status ]] || continue
    status=$(<"$d/status")
    if [[ $status == complete || $status == pending ]]; then
      printf '%s\n' "$d"; return
    fi
  done
}
ensure_no_pending() {
  local last
  last=$(latest_tx)
  if [[ -n $last && $(<"$last/status") == pending ]]; then
    die "Interrupted operation: run bash rollback.sh first (${last##*/})"
  fi
}
set_status() {
  printf '%s\n' "$1" > "$TX/.status.tmp"
  mv -fT -- "$TX/.status.tmp" "$TX/status"
}
begin_tx() {
  TX=$(mktemp -d "$STATE_DIR/transactions/$(date -u +%Y%m%dT%H%M%S.%N)-XXXXXXXX")
  mkdir -- "$TX/files"
  set_status pending
  trap 'rc=$?; if (( rc != 0 )); then info "Incomplete profile ${TX##*/}. Use bash rollback.sh from this project."; fi' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  counter=0
}
regular_or_missing() {
  local p=$1
  [[ ! -L $p && ( ! -e $p || -f $p ) ]] || die "Refusing symlink or non-regular file: $p"
}
file_id() {
  if [[ -f $1 && ! -L $1 ]]; then
    local h attrs
    h=$(sha256sum < "$1") || return
    attrs=$(stat -c '%a:%u:%g' -- "$1") || return
    printf '%s:%s\n' "${h%% *}" "$attrs"
  else
    printf 'missing\n'
  fi
}
# Creates a journal entry. The caller edits $STAGED before committing anything.
stage_file() {
  local destination=$1 entry
  regular_or_missing "$destination"
  (( counter += 1 ))
  printf -v entry '%s/files/%06d' "$TX" "$counter"
  mkdir -- "$entry"
  printf '%s\n' "$destination" > "$entry/path"
  file_id "$destination" > "$entry/pre"
  STAGED=$entry/staged
  if [[ -e $destination ]]; then
    cp -p -- "$destination" "$entry/original"
    cp -p -- "$entry/original" "$STAGED"
  else
    : > "$STAGED"
    chmod 600 "$STAGED"
  fi
}
replace_file() {
  local source=$1 destination=$2 folder temp
  folder=${destination%/*}
  [[ -n $folder ]] || folder=/
  mkdir -p -- "$folder"
  temp=$(mktemp "$folder/.asaka-XXXXXXXX")
  if ! cp -p -- "$source" "$temp" || ! mv -fT -- "$temp" "$destination"; then
    rm -f -- "$temp"
    return 1
  fi
}
commit_files() {
  local entry destination
  for entry in "$TX"/files/*; do
    destination=$(<"$entry/path")
    regular_or_missing "$destination"
    [[ $(file_id "$destination") == $(<"$entry/pre") ]] || die "Changed during installation: $destination"
  done
  for entry in "$TX"/files/*; do
    destination=$(<"$entry/path")
    file_id "$entry/staged" > "$entry/post.tmp"
    mv -T -- "$entry/post.tmp" "$entry/post"
    replace_file "$entry/staged" "$destination"
  done
}
configure_login() {
  local manager target
  [[ $(ps -p 1 -o comm=) == systemd ]] || die 'SDDM configuration requires booted systemd (or use --no-login)'
  manager=$(systemctl show -p Id --value display-manager.service) ||
    die 'Cannot query display-manager.service (try --no-login)'
  case $manager in
    sddm.service) ;;
    display-manager.service|'')
      if [[ -e /etc/systemd/system/display-manager.service || -L /etc/systemd/system/display-manager.service ]]; then
        info 'Existing display-manager.service left unchanged'
        return
      fi
      printf 'enable\n' > "$TX/sddm"
      sudo systemctl enable sddm.service
      ;;
    *) info "Existing display manager preserved: $manager"; return ;;
  esac
  target=$(systemctl get-default)
  if [[ $target == multi-user.target ]]; then
    printf '%s\n' "$target" > "$TX/default-target"
    sudo systemctl set-default graphical.target
  elif [[ $target != graphical.target ]]; then
    info "Unusual boot target preserved: $target"
  fi
}
