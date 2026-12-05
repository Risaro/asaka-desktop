# shellcheck shell=bash
# SPDX-License-Identifier: MIT

setting() {
  local section=$1 key=$2 value=$3
  kwriteconfig6 --file "$STAGED" --group "$section" --key "$key" "$value"
  [[ $(kreadconfig6 --file "$STAGED" --group "$section" --key "$key") == "$value" ]] ||
    die "Cannot set [$section] $key (check for immutable KConfig entries)"
}
asset() {
  stage_file "$2"
  cat -- "$ROOT/assets/$1" > "$STAGED"
}
stage_profile() {
  local perf=$1 decoration=$2
  local file relative g='' k v opacity=0.76 blur=true theme=asaka-glass
  if (( perf )); then opacity=1.0; blur=false; theme=default; fi
  asset palette/BELIAL.colors "$DATA_HOME/color-schemes/BELIAL.colors"
  while IFS= read -r -d '' file; do
    relative=${file#"$ROOT/assets/theme/"}
    asset "theme/$relative" "$DATA_HOME/plasma/desktoptheme/asaka-glass/$relative"
  done < <(find "$ROOT/assets/theme" -type f -print0 | sort -z)
  while IFS= read -r -d '' file; do
    relative=${file#"$ROOT/assets/look-and-feel/"}
    asset "look-and-feel/$relative" "$DATA_HOME/plasma/look-and-feel/io.asaka.desktop/$relative"
  done < <(find "$ROOT/assets/look-and-feel" -type f -print0 | sort -z)
  asset wallpaper/metadata.json "$DATA_HOME/wallpapers/ASAKA/metadata.json"
  asset wallpaper/1920x1080.png "$DATA_HOME/wallpapers/ASAKA/contents/images/1920x1080.png"

  stage_file "$CONFIG_HOME/kdeglobals"
  while IFS= read -r line; do
    case $line in
      \[*\]) g=${line:1:-1} ;;
      *=*) k=${line%%=*}; v=${line#*=}; setting "$g" "$k" "$v" ;;
    esac
  done < "$ROOT/assets/palette/BELIAL.colors"
  setting General ColorScheme BELIAL
  setting General AccentColor 216,216,216
  setting KDE widgetStyle Breeze
  if [[ ! -s $CONFIG_HOME/plasma-org.kde.plasma.desktop-appletsrc ]]; then
    setting KDE LookAndFeelPackage io.asaka.desktop
  else
    info 'Existing panel layout kept; enable Fit Content in the panel editor for the compact dock'
  fi
  setting Icons Theme breeze-dark

  stage_file "$CONFIG_HOME/plasmarc"
  setting Theme name "$theme"
  stage_file "$CONFIG_HOME/kwinrc"
  setting org.kde.kdecoration2 library "$decoration"
  setting Plugins blurEnabled "$blur"
  setting Effect-blur BlurStrength 8
  setting Effect-blur NoiseStrength 1
  setting Effect-blur Saturation 100

  stage_file "$CONFIG_HOME/ghostty/config.ghostty"
  if [[ -f $CONFIG_HOME/ghostty/config && ! -s $STAGED ]]; then
    info 'Ghostty legacy config kept untouched. The new config.ghostty takes precedence.'
  fi
  sed -e "s/@OPACITY@/$opacity/g" -e "s/@BLUR@/$blur/g" \
      "$ROOT/assets/ghostty/config.ghostty" > "$STAGED"
  ghostty +validate-config --config-file="$STAGED"

  asset shell/init.zsh "$CONFIG_HOME/asaka-desktop/init.zsh"
  asset shell/starship.toml "$CONFIG_HOME/asaka-desktop/starship.toml"
  asset shell/fastfetch.jsonc "$CONFIG_HOME/asaka-desktop/fastfetch.jsonc"
  stage_file "$ZRC"
  if ! grep -Fxq -- '# >>> asaka-desktop >>>' "$STAGED"; then
    cat >> "$STAGED" <<'ZRC'

# >>> asaka-desktop >>>
if [[ -r "${XDG_CONFIG_HOME:-$HOME/.config}/asaka-desktop/init.zsh" ]]; then
  source "${XDG_CONFIG_HOME:-$HOME/.config}/asaka-desktop/init.zsh"
fi
# <<< asaka-desktop <<<
ZRC
  fi
  zsh -n "$STAGED"

  asset konsole/BELIAL.profile "$DATA_HOME/konsole/BELIAL.profile"
  stage_file "$DATA_HOME/konsole/BELIAL.colorscheme"
  sed -e "s/@OPACITY@/$opacity/g" -e "s/@BLUR@/$blur/g" \
      "$ROOT/assets/konsole/BELIAL.colorscheme" > "$STAGED"
  stage_file "$CONFIG_HOME/konsolerc"
  setting 'Desktop Entry' DefaultProfile BELIAL.profile
  stage_file "$CONFIG_HOME/yakuakerc"
  setting Window Width 58
  setting Window Height 35
  setting Window Position 50
  asset yakuake/org.kde.yakuake.desktop "$CONFIG_HOME/autostart/org.kde.yakuake.desktop"
}
