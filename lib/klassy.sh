# shellcheck shell=bash
# SPDX-License-Identifier: MIT
# Sourced by install.sh
install_klassy() (
  need git
  [[ -t 0 ]] || die 'An interactive console is required to review the AUR recipe'
  work=$(mktemp -d)
  trap 'rm -rf -- "$work"' EXIT
  git clone --depth=1 "$AUR_URL" "$work/klassy"
  cd -- "$work/klassy" || exit
  info "AUR Klassy revision: $(git rev-parse HEAD)"
  git ls-files
  cat PKGBUILD
  info 'Review all tracked files. The PKGBUILD will be sourced as your user.'
  read -r -p 'Build this checkout [y/N]? ' answer
  [[ $answer == [Yy] ]] || die 'Klassy build cancelled. Rerun without --with-klassy for Breeze.'
  if ! command -v makepkg >/dev/null || ! pacman -Q base-devel >/dev/null 2>&1; then
    sudo pacman -S --needed base-devel
  fi
  export CMAKE_BUILD_PARALLEL_LEVEL=${CMAKE_BUILD_PARALLEL_LEVEL:-4}
  makepkg --syncdeps --cleanbuild --clean
  list=$(makepkg --packagelist)
  candidates=()
  while IFS= read -r file; do
    [[ -f $file && $file != *.sig ]] || continue
    entry=$(pacman -Qp -- "$file")
    [[ ${entry%% *} != klassy ]] || candidates+=("$file")
  done <<< "$list"
  (( ${#candidates[@]} == 1 )) || die 'Expected exactly one package named klassy'
  sudo pacman -U -- "${candidates[0]}"
)
