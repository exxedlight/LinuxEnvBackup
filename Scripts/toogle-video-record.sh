#!/bin/env bash

if pgrep -x wf-recorder >/dev/null; then
    # Остановка
    pkill -INT -x wf-recorder
    canberra-gtk-play -f ~/Env/Sounds/video-record-end.wav >/dev/null 2>&1 &
    # notify-send "Screenrecord" "Recording ended"
else
    # Запуск
    mkdir -p ~/Screenshots
    canberra-gtk-play -f ~/Env/Sounds/video-record-start.wav >/dev/null 2>&1 &
    wf-recorder \
        -a --audio="alsa_output.pci-0000_00_1f.3-platform-skl_hda_dsp_generic.HiFi__Headphones__sink.monitor" \
        --file-format=mp4 \
        -f ~/Screenshots/videorecord-$(date +%Y%m%d-%H%M%S.%3N).mp4 &
    # notify-send "Screenrecord" "Recording started"
fi