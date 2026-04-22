#!/bin/sh

STATE_FILE="$HOME/.cache/power-mode-state"
[ -d "$(dirname "$STATE_FILE")" ] || mkdir -p "$(dirname "$STATE_FILE")"

while true; do
    if [ "$(cat /sys/class/power_supply/ACAD/online 2>/dev/null)" != "1" ]; then
        TARGET_MODE="eco"
        TARGET_FREQ="800000"
        #BRIGHTNESS="60%"
        NOTIFY_TITLE="AC OFF"
        NOTIFY_BODY="󰚦 󰁹 \tNo power supply, using battery"
    else
        TARGET_MODE="balanced"
        TARGET_FREQ="2500000"
        #BRIGHTNESS="100%"
        NOTIFY_TITLE="AC ON"
        NOTIFY_BODY="󰚥 󰂅 \tPower supply connected"
    fi

    # Читаем текущее состояние
    if [ -f "$STATE_FILE" ]; then
        read -r CURRENT_MODE CURRENT_FREQ < "$STATE_FILE"
    else
        CURRENT_MODE=""
        CURRENT_FREQ=""
    fi

    # Only if MODE or FREQ changed
    if [ "$CURRENT_MODE" != "$TARGET_MODE" ] || [ "$CURRENT_FREQ" != "$TARGET_FREQ" ]; then
        if [ -n "$TARGET_FREQ" ]; then
            
            ~/.config/waybar/scripts/power-plan-change.sh "$TARGET_MODE" "$TARGET_FREQ"
        else
            ~/.config/waybar/scripts/power-plan-change.sh "$TARGET_MODE"
        fi
        #brightnessctl set "$BRIGHTNESS"
        notify-send --app-name "silent-notify" "$NOTIFY_TITLE" "$NOTIFY_BODY"
        
        # === ENABLE HYPRIDLE IF ON BATTERY ===
        if [ "$(cat /sys/class/power_supply/ACAD/online 2>/dev/null)" != "1" ]; then
            if ! pidof hypridle >/dev/null; then
                hypridle >/dev/null 2>&1 &
            fi
        else
            pkill -f hypridle 2>/dev/null
        fi

        echo "$TARGET_MODE $TARGET_FREQ" > "$STATE_FILE"
    fi

    sleep 2
done