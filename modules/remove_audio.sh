#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to remove audio tracks from videos.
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

MODULE_NAME="Remove Audio"
MODULE_DESCRIPTION="Remove audio track from a video file or all videos in a folder."
MODULE_COMMAND="remove-audio"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Input file or directory."
    echo "  -o <output>   Output file (only for single file input)."
    echo "  -h            Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools remove-audio -i input.mp4 -o output.mp4"
    echo "  video-tools remove-audio -i folder/"
}

function remove_audio_single_file() {
    local input_path="$1" output_path="$2"
    local base_name
    base_name=$(basename "$input_path")

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" no_audio "${base_name##*.}")

    log_info "Removing audio from $base_name..."

    if ! run_ffmpeg "$output_path" -i "$input_path" -an -c copy -dn; then
        log_error "Failed to remove audio from $base_name"
        return 1
    fi
    vt_report_ok "$input_path" "$output_path"
}

function run_batch_process() {
    local input_path="$1"
    local output_path="$2"

    check_dependency "ffmpeg" "required"

    vt_run_inputs "$input_path" "$output_path" remove_audio_single_file
}

function run_interactive_menu() {
  select_file_or_folder "Select a file or folder to remove audio from:"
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
