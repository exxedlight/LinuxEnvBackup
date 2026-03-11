#!/bin/sh
mkdir -p ~/Screenshots
title="$(hyprctl activewindow -j | jq -r ".title // empty" | tr -d '/[:cntrl:]' | cut -c1-100)"
[ -z "$title" ] && title="screenshot"
timestamp=$(date +%Y%m%d%H%M%S.%3N)
filename="$title - $timestamp.png"
canberra-gtk-play -f ~/Env/Sounds/shutter1.wav >/dev/null 2>&1 &
grim - | tee ~/Screenshots/"$filename" | wl-copy