#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to resize/scale videos to specific dimensions.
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

MODULE_NAME="Resize Video"
MODULE_DESCRIPTION="Resize/scale video to specific width and height."
MODULE_COMMAND="resize"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>     Input video file or folder."
    echo "  -w <width>     Target width in pixels."
    echo "  -h <height>    Target height in pixels."
    echo "  --keep-ar      Keep aspect ratio (letterbox/pillarbox)."
    echo "  -o <output>    Output file (single file mode only)."
    echo "  -h             Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools resize -i video.mp4 -w 1920 -h 1080 -o hd.mp4"
    echo "  video-tools resize -i video.mp4 -w 720 -h 720 --keep-ar"
}

function resize_single_file() {
    local input_path="$1" output_path="$2" width="$3" height="$4" keep_ar="$5"
    local base_name
    base_name=$(basename "$input_path")

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" resized mp4)

    # A single dimension keeps the aspect ratio: -2 lets ffmpeg derive the other one (kept even)
    { [ -z "$width" ] || [ "$width" = "0" ]; } && width=-2
    { [ -z "$height" ] || [ "$height" = "0" ]; } && height=-2
    local scale_filter="scale=$width:$height"
    [ "$keep_ar" = "1" ] && scale_filter="scale=$width:$height:force_original_aspect_ratio=decrease,pad=$width:$height:(ow-iw)/2:(oh-ih)/2"

    log_info "Resizing '$base_name' to ${width}x${height}..."

    if ! run_ffmpeg "$output_path" -i "$input_path" -filter:v "$scale_filter" -c:a copy; then
        log_error "Resize failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path" "width=$width" "height=$height"
}

function run_batch_process() {
    local input_path="$1"
    local width="$2"
    local height="$3"
    local keep_ar="$4"
    local output_path="$5"

    check_dependency "ffmpeg" "required"
    [ -z "$width" ] || require_uint "Width (-w)" "$width" 1 32768
    [ -z "$height" ] || require_uint "Height (-h)" "$height" 1 32768
    [ -n "$width" ] || [ -n "$height" ] || die "At least one of -w or -h is required."

    vt_run_inputs "$input_path" "$output_path" resize_single_file "$width" "$height" "$keep_ar"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder to resize:"
    if [ $? -ne 0 ]; then return; fi

    local width
    read -p "Enter target width (or 0 to auto): " width

    local height
    read -p "Enter target height (or 0 to auto): " height

    [ -z "$width" ] && width=0
    [ -z "$height" ] && height=0
    [ "$width" -eq 0 ] && [ "$height" -eq 0 ] && { log_error "At least one dimension required."; return; }

    local keep_ar
    read -p "Keep aspect ratio? (Y/n): " keep_ar
    [ -z "$keep_ar" ] && keep_ar="y"

    run_batch_process "$SELECTED_PATH" "$width" "$height" "$([ "$keep_ar" = "y" ] && echo 1 || echo 0)" ""
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" WIDTH="" HEIGHT="" KEEP_AR="0"

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:w:h:o:-:" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        w) WIDTH="$OPTARG" ;;
        h) HEIGHT="$OPTARG" ;;
        o) OUTPUT="$OPTARG" ;;
        -) case "$OPTARG" in
               keep-ar) KEEP_AR="1" ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$WIDTH" "$HEIGHT" "$KEEP_AR" "$OUTPUT"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
