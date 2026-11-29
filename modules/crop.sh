#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to crop videos to specific pixel dimensions.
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

MODULE_NAME="Crop Video"
MODULE_DESCRIPTION="Crop video to specific pixel dimensions."
MODULE_COMMAND="crop"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Input video file or folder."
    echo "  -w <width>    Crop width in pixels."
    echo "  -h <height>   Crop height in pixels."
    echo "  -x <x>        X offset (default: center)."
    echo "  -y <y>        Y offset (default: center)."
    echo "  -o <output>   Output file (single file mode only)."
    echo "  -h            Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools crop -i video.mp4 -w 1280 -h 720 -o cropped.mp4"
    echo "  video-tools crop -i video.mp4 -w 640 -h 640 -x 0 -y 0"
}

function crop_single_file() {
    local input_path="$1" output_path="$2" width="$3" height="$4" x_off="$5" y_off="$6"
    local base_name
    base_name=$(basename "$input_path")

    # Centre the crop when no offset was given, and never go below zero
    local dims orig_w orig_h
    dims=$(get_video_dimensions "$input_path")
    orig_w="${dims%%,*}"
    orig_h="${dims##*,}"
    if [[ "$orig_w" =~ ^[0-9]+$ && "$orig_h" =~ ^[0-9]+$ ]]; then
        [ -z "$x_off" ] && x_off=$(( (orig_w - width) / 2 ))
        [ -z "$y_off" ] && y_off=$(( (orig_h - height) / 2 ))
    fi
    x_off="${x_off:-0}"; y_off="${y_off:-0}"
    [ "$x_off" -lt 0 ] && x_off=0
    [ "$y_off" -lt 0 ] && y_off=0

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" cropped mp4)

    log_info "Cropping '$base_name' to ${width}x${height}..."

    if ! run_ffmpeg "$output_path" -i "$input_path" -filter:v "crop=$width:$height:$x_off:$y_off" -c:a copy; then
        log_error "Cropping failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path" "width=$width" "height=$height"
}

function run_batch_process() {
    local input_path="$1"
    local width="$2"
    local height="$3"
    local x_off="$4"
    local y_off="$5"
    local output_path="$6"

    check_dependency "ffmpeg" "required"
    require_uint "Width (-w)" "$width" 1 32768
    require_uint "Height (-h)" "$height" 1 32768
    [ -z "$x_off" ] || require_uint "X offset (-x)" "$x_off" 0 32768
    [ -z "$y_off" ] || require_uint "Y offset (-y)" "$y_off" 0 32768

    vt_run_inputs "$input_path" "$output_path" crop_single_file "$width" "$height" "$x_off" "$y_off"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder to crop:"
    if [ $? -ne 0 ]; then return; fi

    local width
    read -p "Enter crop width in pixels: " width
    [ -z "$width" ] && { log_error "Width is required."; return; }

    local height
    read -p "Enter crop height in pixels: " height
    [ -z "$height" ] && { log_error "Height is required."; return; }

    run_batch_process "$SELECTED_PATH" "$width" "$height" "" "" ""
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" WIDTH="" HEIGHT="" X="" Y=""

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:w:h:x:y:o:" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        w) WIDTH="$OPTARG" ;;
        h) HEIGHT="$OPTARG" ;;
        x) X="$OPTARG" ;;
        y) Y="$OPTARG" ;;
        o) OUTPUT="$OPTARG" ;;
        *) usage; exit 0 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$WIDTH" "$HEIGHT" "$X" "$Y" "$OUTPUT"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
