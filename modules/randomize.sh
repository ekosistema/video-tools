#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to randomize video clips for glitch effects.
# Author: CeleroLab
# License: MIT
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

MODULE_NAME="Randomize Video"
MODULE_DESCRIPTION="Split a video into 1s clips, shuffle them, and merge back."
MODULE_COMMAND="randomize"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Input video file or folder."
    echo "  -o <output>   Output randomized video file (single file mode only)."
    echo "  -h            Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools randomize -i video.mp4 -o glitched.mp4"
    echo "  video-tools randomize -i folder/"
}

function randomize_single_file() {
    local input_path="$1" output_path="$2"

    local shuffler="shuf"
    if [ "$ENVIRONMENT" = "MACOS" ]; then
        shuffler="gshuf"
        check_dependency "gshuf" || die "'gshuf' is required on macOS. Install it with: brew install coreutils"
    elif ! command -v shuf &> /dev/null; then
        die "'shuf' command not found."
    fi

    local base_name
    base_name=$(basename "$input_path")
    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" randomized "${base_name##*.}")

    local temp_dir list_file
    vt_mktemp -d; temp_dir="$REPLY"
    vt_mktemp; list_file="$REPLY"

    log_info "Splitting $base_name into 1-second fragments (audio is not kept)..."
    # The segment muxer writes many files itself, so no single output is managed here
    if ! run_ffmpeg "" -i "$input_path" -an -c copy -dn -map 0 -segment_time 1 -f segment -reset_timestamps 1 "$temp_dir/out%03d.mp4"; then
        log_error "Splitting failed for $base_name"
        return 1
    fi

    log_info "Shuffling clips..."
    local file abs_file
    while IFS= read -r file; do
        abs_file="$(absolutize_path "$file")"
        abs_file="$(fix_path_for_wsl "$abs_file")"
        echo "file '${abs_file//\'/\'\\\'\'}'" >> "$list_file"
    done < <(find "$temp_dir" -name '*.mp4' | sort | $shuffler)

    log_info "Concatenating..."
    if ! run_ffmpeg "$output_path" -f concat -safe 0 -i "$list_file" -c copy; then
        log_error "Failed to randomize $input_path"
        return 1
    fi
    vt_report_ok "$input_path" "$output_path"
}

function run_batch_process() {
    local input_path="$1"
    local output_path="$2"

    check_dependency "ffmpeg" "required"

    vt_run_inputs "$input_path" "$output_path" randomize_single_file
}

function run_interactive_menu() {
  select_file_or_folder "Select a video file or folder to randomize:"
  if [ $? -ne 0 ]; then return; fi
  
  run_batch_process "$SELECTED_PATH" ""
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT=""

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:o:h" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        o) OUTPUT="$OPTARG" ;;
        h) usage; exit 0 ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$OUTPUT"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
