# SPDX-License-Identifier: MIT
[[ -o interactive ]] || return 0
if [[ -z "${ASAKA_INIT_DONE:-}" ]]; then
  typeset -g ASAKA_INIT_DONE=1
  typeset -g ASAKA_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/asaka-desktop"
  if (( $+commands[starship] )) && (( ! $+functions[starship_precmd] )); then
    export STARSHIP_CONFIG="${STARSHIP_CONFIG:-$ASAKA_CONFIG_DIR/starship.toml}"
    eval "$(starship init zsh)"
  fi
  asaka-fetch() {
    command fastfetch --config "$ASAKA_CONFIG_DIR/fastfetch.jsonc" "$@"
  }
  if [[ ${BELIAL_FASTFETCH:-0} == 1 ]] && (( $+commands[fastfetch] )); then
    asaka-fetch
  fi
fi
