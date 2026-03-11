#!/bin/sh

if [ "$#" -ne 2 ]; then
    echo "Using: $0 <input> <output>" >&2
    exit 1
fi

input="$1"
output="$2"

# -v quiet -> less output
# -y -> silent rewrite
ffmpeg -v quiet -y -i "$input" "$output"