#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0 — Progress Bar Library
# Copyright (C) 2025 CeleroLab
#
# Description: Real-time progress for ffmpeg operations, with speed and ETA.
# On a terminal it redraws one line; elsewhere (pipes, logs, CI) it prints a
# plain line every 10% so output stays readable.
# ==============================================================================

function get_media_duration() {
    local file="$1"
    ffprobe -v error -show_entries format=duration -of csv=p=0 "$file" 2>/dev/null | cut -d. -f1
}

# format_eta <seconds>: "42s", "3m05s", "1h02m"
function format_eta() {
    local s="$1"
    if [ "$s" -ge 3600 ]; then
        printf '%dh%02dm' $((s / 3600)) $(((s % 3600) / 60))
    elif [ "$s" -ge 60 ]; then
        printf '%dm%02ds' $((s / 60)) $((s % 60))
    else
        printf '%ds' "$s"
    fi
}

# draw_progress_bar <pct> [suffix text]
function draw_progress_bar() {
    local pct=$1 suffix="$2"
    local bar_width=30
    local filled=$((pct * bar_width / 100))
    local empty=$((bar_width - filled))
    local bar_done bar_todo
    printf -v bar_done '%*s' "$filled" ''
    printf -v bar_todo '%*s' "$empty" ''
    # \033[K clears leftovers from a longer previous line
    printf '\r  %b[%s>%s]%b %3d%% %s\033[K' "${CYAN:-}" "${bar_done// /=}" "$bar_todo" "${NC:-}" "$pct" "$suffix"
}

# run_with_progress <input-for-duration> <ffmpeg args...>
function run_with_progress() {
    local input_file="$1"
    shift
    local ffmpeg_args=("$@")

    local total_duration
    total_duration=$(get_media_duration "$input_file")
    if [ -z "$total_duration" ] || [ "$total_duration" -eq 0 ]; then
        ffmpeg -nostdin "${ffmpeg_args[@]}" -v error -y
        return $?
    fi

    local interactive=0
    [ -t 1 ] && interactive=1

    # ffmpeg writes progress to stdout (pipe:1): no FIFOs, so it behaves the same on
    # Linux and macOS regardless of how the process is launched.
    ffmpeg -nostdin "${ffmpeg_args[@]}" -progress pipe:1 -nostats -v error -y | {
        local line time_str current_seconds pct speed="" eta="" suffix elapsed next_mark=10
        local start=$SECONDS
        while IFS= read -r line; do
            case "$line" in
                speed=*)
                    speed="${line#speed=}"
                    [ "$speed" = "N/A" ] && speed=""
                    ;;
                out_time=*)
                    time_str="${line#out_time=}"
                    [[ "$time_str" =~ ^([0-9]+):([0-9]+):([0-9]+) ]] || continue
                    current_seconds=$((10#${BASH_REMATCH[1]} * 3600 + 10#${BASH_REMATCH[2]} * 60 + 10#${BASH_REMATCH[3]}))
                    pct=$((current_seconds * 100 / total_duration))
                    [ "$pct" -gt 100 ] && pct=100
                    elapsed=$((SECONDS - start))
                    eta=""
                    if [ "$pct" -gt 0 ] && [ "$pct" -lt 100 ] && [ "$elapsed" -ge 2 ]; then
                        eta="ETA $(format_eta $((elapsed * (100 - pct) / pct)))"
                    fi
                    suffix="${speed:+$speed }${eta}"
                    if [ "$interactive" -eq 1 ]; then
                        draw_progress_bar "$pct" "$suffix"
                    elif [ "$pct" -ge "$next_mark" ]; then
                        printf '  progress %d%% %s\n' "$pct" "$suffix"
                        next_mark=$(( (pct / 10 + 1) * 10 ))
                    fi
                    ;;
                progress=end)
                    if [ "$interactive" -eq 1 ]; then
                        draw_progress_bar 100 "done in $(format_eta $((SECONDS - start)))"
                        echo ""
                    else
                        printf '  progress 100%% done in %s\n' "$(format_eta $((SECONDS - start)))"
                    fi
                    ;;
            esac
        done
    }
    return "${PIPESTATUS[0]}"
}
