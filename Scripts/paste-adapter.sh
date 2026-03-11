#!/bin/bash

# paste-adapter.sh - Wayland clipboard to file adapter (multi-file support)
# Usage: paste-adapter.sh [--dir=PATH] [--name=PREFIX]
#   --dir, -d   : target directory (default: current directory)
#   --name, -n  : custom filename or prefix for multiple files (optional)

set -e

# Parse named arguments
TARGET_DIR="."
CUSTOM_NAME=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dir|-d) TARGET_DIR="$2"; shift 2 ;;
        --dir=*|-d=*) TARGET_DIR="${1#*=}"; shift ;;
        --name|-n) CUSTOM_NAME="$2"; shift 2 ;;
        --name=*|-n=*) CUSTOM_NAME="${1#*=}"; shift ;;
        *) echo "Unknown arg: $1" >&2; exit 1 ;;
    esac
done

TARGET_DIR="$(cd "$TARGET_DIR" 2>/dev/null && pwd)" || { echo "Error: Invalid dir: $TARGET_DIR" >&2; exit 1; }

gen_name() { echo "$(date +%Y%m%d%H%M%S.%3N).${1:-bin}"; }

decode_uri() {
    local uri="$1" result=""
    if command -v gio &>/dev/null; then
        result=$(gio uri-decode "$uri" 2>/dev/null | tr -d '\r\n')
        [[ -n "$result" ]] && { printf '%s' "$result"; return 0; }
    fi
    local encoded="${uri#file://}" i=0
    while [[ $i -lt ${#encoded} ]]; do
        local char="${encoded:$i:1}"
        if [[ "$char" == "%" && $i -le $((${#encoded} - 3)) ]]; then
            local hex="${encoded:$((i+1)):2}"
            if [[ "$hex" =~ ^[0-9A-Fa-f]{2}$ ]]; then
                result+=$(printf "\\x$hex"); i=$((i + 3)); continue
            fi
        fi
        result+="$char"; i=$((i + 1))
    done
    printf '%s' "$result" | tr -d '\r'
}

# Conflict resolution dialog (zenity with extra-button text parsing)
resolve_conflict() {
    local file="$1" all_flag="$2"
    
    [[ "$all_flag" == "rename_all" ]] && { echo "rename"; return 0; }
    [[ "$all_flag" == "overwrite_all" ]] && { echo "overwrite"; return 0; }
    [[ "$all_flag" == "skip_all" ]] && { echo "skip"; return 0; }
    
    # Console fallback
    if ! command -v zenity &>/dev/null || [[ -z "$WAYLAND_DISPLAY" && -z "$DISPLAY" ]]; then
        echo -n "⚠ '$(basename "$file")' exists. [O]verwrite/[S]kip/[R]ename/[A]ll overwrite/[X] all skip? " >&2
        read -r ans < /dev/tty
        case "$ans" in
            o|O) echo "overwrite" ;; a|A) echo "overwrite_all" ;;
            s|S) echo "skip" ;; x|X) echo "skip_all" ;;
            r|R) echo "rename" ;; *) echo "skip" ;;
        esac
        return 0
    fi
    
    # Zenity: capture stdout and exit code separately
    local zenity_output zenity_exit
    set +e
    zenity_output=$(zenity --question \
        --title="Conflict" \
        --text="File '$(basename "$file")' already exists." \
        --ok-label="Overwrite" \
        --cancel-label="Skip" \
        --extra-button="All: Rename" \
        --extra-button="All: Overwrite" \
        --extra-button="All: Skip" \
        2>/dev/null)
    zenity_exit=$?
    set -e
    
    # Parse result: exit 0 = OK (Overwrite), exit 1 + stdout text = extra button
    if [[ $zenity_exit -eq 0 ]]; then
        echo "overwrite"
    elif [[ $zenity_exit -eq 1 ]]; then
        case "$zenity_output" in
            *"All: Rename"*) echo "rename_all" ;;
            *"All: Overwrite"*) echo "overwrite_all" ;;
            *"All: Skip"*) echo "skip_all" ;;
            *) echo "skip" ;;
        esac
    else
        echo "skip"
    fi
    return 0
}

# Process a list of file URIs (multi-file + conflict dialog)
process_files() {
    local -a uris=("$@")
    local count=${#uris[@]}
    local all_action=""
    
    for i in "${!uris[@]}"; do
        local SRC=$(decode_uri "${uris[$i]}")
        [[ ! -f "$SRC" ]] && { echo "⚠ Skip (not found): $SRC" >&2; continue; }
        
        # Name logic
        if [[ $count -eq 1 && -n "$CUSTOM_NAME" ]]; then
            NAME="$CUSTOM_NAME"
        elif [[ -n "$CUSTOM_NAME" ]]; then
            local ext="${SRC##*.}"
            NAME=$(printf "%s_%03d.%s" "$CUSTOM_NAME" $((i+1)) "$ext")
        else
            NAME=$(basename "$SRC")
        fi
        
        local final_path="$TARGET_DIR/$NAME"
        
        # Conflict handling
        if [[ -e "$final_path" ]]; then
            local action=$(resolve_conflict "$final_path" "$all_action")
            case "$action" in
                overwrite|overwrite_all)
                    [[ "$action" == "overwrite_all" ]] && all_action="overwrite_all"
                    ;;
                skip|skip_all)
                    [[ "$action" == "skip_all" ]] && all_action="skip_all"
                    echo "⊘ Skip: $NAME" >&2
                    continue
                    ;;
                rename|rename_all)
                    [[ "$action" == "rename_all" ]] && all_action="rename_all"
                    local base="${NAME%.*}" ext="${NAME##*.}"
                    [[ "$NAME" == "$ext" ]] && base="$NAME" && ext=""
                    local c=1 new_name
                    while true; do
                        new_name="${base} ${c}${ext:+.$ext}"
                        [[ ! -e "$TARGET_DIR/$new_name" ]] && break
                        ((c++))
                    done
                    NAME="$new_name"
                    final_path="$TARGET_DIR/$NAME"
                    echo "↻ Renamed: $NAME" >&2
                    ;;
                quit_all)
                    echo "⚠ Stopped by user" >&2
                    return 1
                    ;;
            esac
        fi
        
        cp -v "$SRC" "$final_path"
        echo "✓ [$((i+1))/$count] $NAME"
    done
}

TYPES=$(wl-paste --list-types 2>/dev/null)
[[ -z "$TYPES" ]] && { echo "Error: Clipboard empty" >&2; exit 1; }

# Handle x-special/gnome-copied-files (GTK/GNOME)
if echo "$TYPES" | grep -q "x-special/gnome-copied-files"; then
    CONTENT=$(wl-paste -t x-special/gnome-copied-files | tr -d '\r')
    mapfile -t URIS < <(echo "$CONTENT" | tail -n +2 | grep -v '^$')
    [[ ${#URIS[@]} -eq 0 ]] && { echo "Error: No files in clipboard" >&2; exit 1; }
    process_files "${URIS[@]}"; exit 0
fi

# Handle text/uri-list (generic)
if echo "$TYPES" | grep -q "text/uri-list"; then
    mapfile -t URIS < <(wl-paste -t text/uri-list | tr -d '\r' | grep -v '^$')
    [[ ${#URIS[@]} -eq 0 ]] && { echo "Error: No URIs in clipboard" >&2; exit 1; }
    process_files "${URIS[@]}"; exit 0
fi

# Handle images (single)
if echo "$TYPES" | grep -qE "image/(png|jpeg|webp)"; then
    EXT=$(echo "$TYPES" | grep -oE "image/(png|jpeg|webp)" | head -1 | cut -d/ -f2)
    [[ "$EXT" == "jpeg" ]] && EXT="jpg"
    NAME="${CUSTOM_NAME:-$(gen_name "$EXT")}"
    [[ "$NAME" != *.$EXT ]] && NAME="$NAME.$EXT"
    wl-paste -t "image/$EXT" > "$TARGET_DIR/$NAME"
    echo "✓ Saved: $NAME"; exit 0
fi

# Handle text (single)
if echo "$TYPES" | grep -qE "text/plain|UTF8_STRING"; then
    if [[ -n "$CUSTOM_NAME" && "$CUSTOM_NAME" == *.* ]]; then
        NAME="$CUSTOM_NAME"
    else
        NAME="${CUSTOM_NAME:-$(gen_name "txt")}"
        [[ "$NAME" != *.txt ]] && NAME="$NAME.txt"
    fi
    wl-paste > "$TARGET_DIR/$NAME"
    echo "✓ Saved: $NAME"; exit 0
fi

# Fallback: raw binary
NAME="${CUSTOM_NAME:-$(gen_name "bin")}"
wl-paste > "$TARGET_DIR/$NAME"
echo "✓ Saved: $NAME (raw)"