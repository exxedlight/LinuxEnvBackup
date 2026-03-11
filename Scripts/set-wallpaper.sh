#!/bin/sh

[ -z "$1" ] && { echo "Usage: $0 <wallpaper>"; exit 1; }
[ ! -f "$1" ] && { echo "File not found: $1"; exit 1; }

LINK_PATH="$HOME/Env/Wallpapers/hyprwallpaper"
rm -f "$LINK_PATH"
ln -sf "$1" "$LINK_PATH"

pkill hyprpaper; hyprpaper & disown