#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to trim a specific segment from a video.
# ==============================================================================

SOURCE="${BASH_SOURCE[0]}"
while [ -h "$SOURCE" ]; do
  DIR="$( cd -P "$( dirname "$SOURCE" )" && pwd )"
  SOURCE="$(readlink "$SOURCE")"
  [[ $SOURCE != /* ]] && SOURCE="$DIR/$SOURCE"
done
DIR="$( cd -P "$( dirname "$SOURCE" )" && pwd )"
PROJECT_ROOT="$(dirname "$DIR")"

[[ -n "$VT_COMMON_LOADED" ]] || source "$PROJECT_ROOT/lib/module_common.sh"
# A session open during an upgrade keeps old libraries in memory but reads modules from disk
[ "${VT_LIB_API:-0}" -ge 1 ] || { echo "video-tools was updated while this session was open: please restart it." >&2; exit 1; }

MODULE_NAME="Trim Video"
MODULE_DESCRIPTION="Trim a specific segment from a video by start/end time."
MODULE_COMMAND="trim"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Input video file or folder."
    echo "  -s <time>     Start time (e.g. 00:30, 90, 1:30, 1m30s)."
    echo "  -e <time>     End time (e.g. 01:00, 120, 2:30, 2m)."
    echo "  -o <output>   Output file (single file mode only)."
    echo "  --reencode    Cut exactly at the requested frame (re-encodes; the default copies streams and snaps to keyframes)."
    echo "  -h            Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools trim -i video.mp4 -s 00:30 -e 01:30 -o clip.mp4"
    echo "  video-tools trim -i folder/ -s 10 -e 60"
}

function trim_single_file() {
    local input_path="$1" output_path="$2" start_time="$3" end_time="$4" reencode="$5"
    local base_name
    base_name=$(basename "$input_path")

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" trimmed "${base_name##*.}")

    log_info "Trimming '$base_name' from $start_time to ${end_time:-the end}..."

    local args=(-i "$input_path" -ss "$start_time")
    [ -n "$end_time" ] && args+=(-to "$end_time")
    if [ "$reencode" = "1" ]; then
        args+=($(vt_venc h264 18 fast) -c:a aac -b:a 192k)
    else
        args+=(-c copy -dn)
    fi

    if ! run_ffmpeg -p "$input_path" "$output_path" "${args[@]}"; then
        log_error "Trimming failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path" "start=$start_time" "end=$end_time"
}

function run_batch_process() {
    local input_path="$1"
    local start_time="$2"
    local end_time="$3"
    local output_path="$4"
    local reencode="${5:-0}"

    check_dependency "ffmpeg" "required"
    [ -z "$start_time" ] || require_time "Start time (-s)" "$start_time"
    [ -z "$end_time" ] || require_time "End time (-e)" "$end_time"
    start_time=$(normalize_time "$start_time")
    end_time=$(normalize_time "$end_time")
    if [ -n "$start_time" ] && [ -n "$end_time" ] && awk -v s="$(time_to_seconds "$start_time")" -v e="$(time_to_seconds "$end_time")" 'BEGIN { exit !(e <= s) }'; then
        die "End time (-e) must be after start time (-s)."
    fi
    [ -n "$start_time" ] || die "Start time (-s) is required."

    vt_run_inputs "$input_path" "$output_path" trim_single_file "$start_time" "$end_time" "$reencode"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder to trim:"
    if [ $? -ne 0 ]; then return; fi

    local start_time
    read -p "Enter start time (e.g. 00:30 or 90): " start_time
    [ -z "$start_time" ] && { log_error "Start time is required."; return; }

    local end_time
    read -p "Enter end time (e.g. 01:30 or 120, empty = to end): " end_time

    run_batch_process "$SELECTED_PATH" "$start_time" "$end_time" ""
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" START="" END="" REENCODE="0"

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:s:e:o:h-:" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        s) START="$OPTARG" ;;
        e) END="$OPTARG" ;;
        o) OUTPUT="$OPTARG" ;;
        h) usage; exit 0 ;;
        -) case "$OPTARG" in
               reencode) REENCODE="1" ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$START" "$END" "$OUTPUT" "$REENCODE"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
