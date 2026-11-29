#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to turn a video into an optimized animated GIF or WebP.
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

MODULE_NAME="Animated GIF / WebP"
MODULE_DESCRIPTION="Convert a video (or a segment) into an optimized animated GIF or WebP."
MODULE_COMMAND="gif"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>     Input video file or folder."
    echo "  -o <output>    Output file (single file mode only)."
    echo "  -s <time>      Start time (optional, e.g. 5, 00:05, 1m)."
    echo "  -e <time>      End time (optional)."
    echo "  --fps <n>      Frames per second, 1-60 (default: 12)."
    echo "  --width <px>   Output width, 16-4096; 0 keeps the original (default: 480)."
    echo "  --format <f>   gif or webp (default: gif)."
    echo "  -h             Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools gif -i clip.mp4 -s 5 -e 9 --fps 15 -o demo.gif"
    echo "  video-tools gif -i clip.mp4 --format webp --width 320"
}

function gif_single_file() {
    local input_path="$1" output_path="$2" fps="$3" width="$4" format="$5" start_time="$6" end_time="$7"
    local base_name
    base_name=$(basename "$input_path")

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" animated "$format")

    local scale=""
    [ "$width" -gt 0 ] && scale=",scale=${width}:-2:flags=lanczos"

    local args=(-i "$input_path")
    [ -n "$start_time" ] && args+=(-ss "$start_time")
    [ -n "$end_time" ] && args+=(-to "$end_time")
    args+=(-an)

    if [ "$format" = "gif" ]; then
        # One global palette built from the clip keeps colours accurate and the file small
        args+=(-vf "fps=${fps}${scale},split[s0][s1];[s0]palettegen=stats_mode=diff[p];[s1][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle" -loop 0)
    else
        args+=(-vf "fps=${fps}${scale}" -c:v libwebp -q:v 70 -loop 0)
    fi

    log_info "Creating $format from '$base_name' (${fps} fps, width ${width})..."

    if ! run_ffmpeg -p "$input_path" "$output_path" "${args[@]}"; then
        log_error "$format conversion failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path" "fps=$fps" "format=$format"
}

function run_batch_process() {
    local input_path="$1"
    local output_path="$2"
    local fps="${3:-12}"
    local width="${4:-480}"
    local format="${5:-gif}"
    local start_time="$6"
    local end_time="$7"

    check_dependency "ffmpeg" "required"
    require_uint "FPS (--fps)" "$fps" 1 60
    require_uint "Width (--width)" "$width" 0 4096
    [ "$width" -eq 0 ] || [ "$width" -ge 16 ] || die "Width (--width) must be 0 or at least 16."
    require_choice "Format (--format)" "$format" gif webp
    [ -z "$start_time" ] || require_time "Start time (-s)" "$start_time"
    [ -z "$end_time" ] || require_time "End time (-e)" "$end_time"
    start_time=$(normalize_time "$start_time")
    end_time=$(normalize_time "$end_time")
    if [ -n "$start_time" ] && [ -n "$end_time" ]; then require_time_order "$start_time" "$end_time"; fi

    vt_run_inputs "$input_path" "$output_path" gif_single_file "$fps" "$width" "$format" "$start_time" "$end_time"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder to convert:"
    if [ $? -ne 0 ]; then return; fi

    local fmt
    read -p "Format gif or webp (default gif): " fmt
    run_batch_process "$SELECTED_PATH" "" "12" "480" "${fmt:-gif}" "" ""
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" FPS="12" WIDTH="480" FORMAT="gif" START="" END=""

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:o:s:e:h-:" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        o) OUTPUT="$OPTARG" ;;
        s) START="$OPTARG" ;;
        e) END="$OPTARG" ;;
        h) usage; exit 0 ;;
        -) case "$OPTARG" in
               fps) FPS="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               width) WIDTH="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               format) FORMAT="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$OUTPUT" "$FPS" "$WIDTH" "$FORMAT" "$START" "$END"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
