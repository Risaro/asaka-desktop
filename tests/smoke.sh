#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -Eeuo pipefail
export LC_ALL=C
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
(( EUID != 0 )) || { echo 'Run smoke.sh as a regular user' >&2; exit 1; }
export HOME="$tmp/home with spaces"
export XDG_CONFIG_HOME="$HOME/custom config" XDG_DATA_HOME="$HOME/custom data" XDG_STATE_HOME="$HOME/custom state"
export ZDOTDIR="$HOME/custom zsh"
mkdir -p "$HOME" "$XDG_CONFIG_HOME/ghostty" "$ZDOTDIR" "$tmp/bin"
export PATH="$tmp/bin:$PATH"
if [[ ${ASAKA_NATIVE_TESTS:-0} != 1 ]]; then
  for f in kwriteconfig6 kreadconfig6; do ln -s "$ROOT/tests/kconfig.py" "$tmp/bin/$f"; done
  cat > "$tmp/bin/ghostty" <<'STUB'
#!/usr/bin/env bash
set -eu
[[ $1 == +validate-config && $2 == --config-file=* ]]
config=${2#--config-file=}
grep -q -E '^background-opacity = (0\.76|1\.0)$' "$config"
grep -q -E '^background-blur = (true|false)$' "$config"
! grep -q '@' "$config"
STUB
  chmod +x "$tmp/bin/ghostty"
fi
cat > "$tmp/bin/pgrep" <<'STUB'
#!/usr/bin/env bash
exit 1
STUB
chmod +x "$tmp/bin/pgrep"
for f in "$ROOT"/*.sh "$ROOT"/lib/*.sh; do bash -n "$f"; done
zsh -n "$ROOT/assets/shell/init.zsh"
bash "$ROOT/install.sh" --dry-run --amd --performance --with-klassy > "$tmp/dry"
grep -q vulkan-radeon "$tmp/dry"
grep -q 'Performance profile' "$tmp/dry"
[[ ! -e $XDG_STATE_HOME ]]
if bash "$ROOT/install.sh" --should-fail >"$tmp/fail" 2>&1; then exit 1; fi

printf '# existing shell\n' > "$ZDOTDIR/.zshrc"
printf '[Other]\nKeep=this\n' > "$XDG_CONFIG_HOME/kdeglobals"
printf 'font-size = 15\n' > "$XDG_CONFIG_HOME/ghostty/config.ghostty"
chmod 640 "$XDG_CONFIG_HOME/kdeglobals"
cp -a "$HOME" "$tmp/before"
apply() (
  set -Eeuo pipefail
  source "$ROOT/lib/common.sh"
  source "$ROOT/lib/profile.sh"
  require_user; lock_state; ensure_no_pending; begin_tx
  stage_profile "$1" org.kde.breeze
  commit_files
  set_status complete
)
apply 0
grep -q '^background-opacity = 0.76$' "$XDG_CONFIG_HOME/ghostty/config.ghostty"
grep -q '^background-blur = true$' "$XDG_CONFIG_HOME/ghostty/config.ghostty"
grep -q '^window-width = 74$' "$XDG_CONFIG_HOME/ghostty/config.ghostty"
grep -q '^LookAndFeelPackage=io.asaka.desktop$' "$XDG_CONFIG_HOME/kdeglobals"
grep -q '^Width=58$' "$XDG_CONFIG_HOME/yakuakerc"
grep -q '^name=asaka-glass$' "$XDG_CONFIG_HOME/plasmarc"
grep -q '^Keep=this$' "$XDG_CONFIG_HOME/kdeglobals"
grep -q '^blurEnabled=true$' "$XDG_CONFIG_HOME/kwinrc"
test "$(stat -c '%a' "$XDG_CONFIG_HOME/kdeglobals")" = 640
apply 1
grep -q '^background-opacity = 1.0$' "$XDG_CONFIG_HOME/ghostty/config.ghostty"
grep -q '^blurEnabled=false$' "$XDG_CONFIG_HOME/kwinrc"
test "$(grep -cF '# >>> asaka-desktop >>>' "$ZDOTDIR/.zshrc")" = 1
bash "$ROOT/rollback.sh" --dry-run
grep -q '^background-opacity = 1.0$' "$XDG_CONFIG_HOME/ghostty/config.ghostty"
bash "$ROOT/rollback.sh"
grep -q '^background-opacity = 0.76$' "$XDG_CONFIG_HOME/ghostty/config.ghostty"
printf '# user edit\n' >> "$ZDOTDIR/.zshrc"
if bash "$ROOT/rollback.sh" >"$tmp/conflict" 2>&1; then exit 1; fi
grep -q 'Edited since installation' "$tmp/conflict"
[[ -f $XDG_CONFIG_HOME/kwinrc ]]
bash "$ROOT/rollback.sh" --force
[[ $(sha256sum < "$XDG_CONFIG_HOME/kdeglobals") == $(sha256sum < "$tmp/before/custom config/kdeglobals") ]]
[[ $(sha256sum < "$XDG_CONFIG_HOME/ghostty/config.ghostty") == $(sha256sum < "$tmp/before/custom config/ghostty/config.ghostty") ]]
[[ $(sha256sum < "$ZDOTDIR/.zshrc") == $(sha256sum < "$tmp/before/custom zsh/.zshrc") ]]
[[ ! -e $XDG_CONFIG_HOME/kwinrc ]]
grep -R -Fq '# user edit' "$XDG_STATE_HOME"
test "$(bash "$ROOT/rollback.sh" --list | grep -c rolled-back)" = 2
if bash "$ROOT/rollback.sh" >"$tmp/no-points" 2>&1; then exit 1; fi
grep -q 'No active' "$tmp/no-points"

# Simulate a crash after the first publish in a partial transaction.
(
  source "$ROOT/lib/common.sh"
  lock_state; begin_tx
  stage_file "$XDG_CONFIG_HOME/partial"
  printf 'partial\n' > "$STAGED"
  file_id "$STAGED" > "${STAGED%/*}/post"
  replace_file "$STAGED" "$XDG_CONFIG_HOME/partial"
  stage_file "$XDG_CONFIG_HOME/never-written"
)
test -f "$XDG_CONFIG_HOME/partial"
bash "$ROOT/rollback.sh"
test ! -e "$XDG_CONFIG_HOME/partial"
test ! -e "$XDG_CONFIG_HOME/never-written"

# Symlinked files are rejected instead of clobbering linked dotfiles.
ln -s "$tmp/before/custom config/kdeglobals" "$XDG_CONFIG_HOME/plasmarc"
if apply 0 >"$tmp/link" 2>&1; then exit 1; fi
grep -q 'Refusing symlink' "$tmp/link"
test -L "$XDG_CONFIG_HOME/plasmarc"
bash "$ROOT/rollback.sh"
echo 'Smoke tests passed'
