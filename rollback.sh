#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -Eeuo pipefail
export LC_ALL=C
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
source "$ROOT/lib/common.sh"
force=0 list=0 keep=0 dry=0
while (( $# )); do
  case $1 in
    --help|-h)
      printf '%s\n' 'Usage: bash rollback.sh [--list|--dry-run] [--force] [--keep-login]' \
        'Restores latest profile. --force saves intervening edits before restoring.' \
        'Packages and upgrades are not undone.'
      exit 0 ;;
    --list) list=1 ;;
    --dry-run) dry=1 ;;
    --force) force=1 ;;
    --keep-login) keep=1 ;;
    *) die "Unknown option: $1" ;;
  esac
  shift
done
require_user
if (( list )); then
  for d in "$STATE_DIR"/transactions/*; do
    [[ -f $d/status ]] || continue
    printf '%s  %s\n' "${d##*/}" "$(<"$d/status")"
  done
  exit 0
fi
if (( !dry )); then require_offline_desktop; lock_state; fi
TX=$(latest_tx)
[[ -n $TX ]] || die 'No active ASAKA restore point'
info "Restore point: ${TX##*/}"
paths=() entries=() conflicts=0 rescue=
for entry in "$TX"/files/*; do
  [[ -f $entry/post ]] || continue
  destination=$(<"$entry/path")
  regular_or_missing "$destination"
  current=$(file_id "$destination")
  prior=$(<"$entry/pre")
  after=$(<"$entry/post")
  [[ $current != "$prior" ]] || continue
  if [[ $prior != missing ]]; then
    [[ $(file_id "$entry/original") == "$prior" ]] || die "Backup damaged for: $destination"
  fi
  if [[ $current != "$after" && $force == 0 ]]; then
    info "Edited since installation: $destination"
    (( conflicts += 1 ))
  else
    info "Restore: $destination"
  fi
  entries+=("$entry"); paths+=("$destination")
done
if (( conflicts )); then
  die 'Nothing restored. Rerun with --force to back up the current files and restore the old profile.'
fi
if (( !keep )); then
  [[ ! -f $TX/default-target ]] || info 'Restore the recorded boot target if it is still graphical.target'
  [[ ! -f $TX/sddm ]] || info 'Disable SDDM if ASAKA enabled it and it is still the display manager'
fi
(( !dry )) || exit 0
if (( force && ${#paths[@]} )); then
  rescue=$(mktemp -d "$TX/rescue-XXXXXXXX")
  for i in "${!paths[@]}"; do
    printf '%s\n' "${paths[i]}" > "$rescue/$i.path"
    [[ ! -f ${paths[i]} ]] || cp -p -- "${paths[i]}" "$rescue/$i.file"
  done
  info "Current files backed up to: $rescue"
fi
for i in "${!paths[@]}"; do
  if [[ -f ${entries[i]}/original ]]; then
    replace_file "${entries[i]}/original" "${paths[i]}"
  else
    rm --force -- "${paths[i]}"
  fi
done
if (( !keep )); then
  if [[ -f $TX/default-target && $(systemctl get-default) == graphical.target ]]; then
    sudo systemctl set-default "$(<"$TX/default-target")"
  fi
  if [[ -f $TX/sddm && $(systemctl show -p Id --value display-manager.service) == sddm.service ]]; then
    sudo systemctl disable sddm.service
  fi
fi
set_status rolled-back
info 'Restored. Packages and system updates were retained.'
