#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to rotate or flip a video.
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

MODULE_NAME="Rotate / Flip"
MODULE_DESCRIPTION="Rotate a video by 90, 180 or 270 degrees, or flip it horizontally/vertically."
MODULE_COMMAND="rotate"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Input video file or folder."
    echo "  -a <angle>    90, 180, 270 (clockwise), hflip or vflip (default: 90)."
    echo "  -o <output>   Output file (single file mode only)."
    echo "  -h            Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools rotate -i phone.mp4 -a 90 -o upright.mp4"
    echo "  video-tools rotate -i folder/ -a hflip"
}

function rotate_single_file() {
    local input_path="$1" output_path="$2" angle="$3"
    local base_name
    base_name=$(basename "$input_path")

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" rotated "${base_name##*.}")

    local filter
    case "$angle" in
        90)    filter="transpose=1" ;;
        270)   filter="transpose=2" ;;
        180)   filter="hflip,vflip" ;;
        hflip) filter="hflip" ;;
        vflip) filter="vflip" ;;
    esac

    log_info "Applying '$angle' to '$base_name'..."

    if ! run_ffmpeg -p "$input_path" "$output_path" -i "$input_path" -vf "$filter" $(vt_venc h264 18 fast) -c:a copy; then
        log_error "Rotation failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path" "angle=$angle"
}

function run_batch_process() {
    local input_path="$1"
    local output_path="$2"
    local angle="${3:-90}"

    check_dependency "ffmpeg" "required"
    require_choice "Angle (-a)" "$angle" 90 180 270 hflip vflip

    vt_run_inputs "$input_path" "$output_path" rotate_single_file "$angle"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder to rotate:"
    if [ $? -ne 0 ]; then return; fi

    local angle
    read -p "Angle 90, 180, 270, hflip or vflip (default 90): " angle
    run_batch_process "$SELECTED_PATH" "" "${angle:-90}"
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" ANGLE="90"

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:o:a:h" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        o) OUTPUT="$OPTARG" ;;
        a) ANGLE="$OPTARG" ;;
        h) usage; exit 0 ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$OUTPUT" "$ANGLE"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
