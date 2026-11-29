#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to overlay a logo or image watermark on a video.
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

MODULE_NAME="Watermark"
MODULE_DESCRIPTION="Overlay a logo or image on a video with position, size and opacity."
MODULE_COMMAND="watermark"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>       Input video file or folder."
    echo "  -w <image>       Watermark image (PNG with transparency works best)."
    echo "  -o <output>      Output file (single file mode only)."
    echo "  --position <p>   tl, tr, bl, br or center (default: br)."
    echo "  --margin <px>    Distance from the edges (default: 10)."
    echo "  --size <pct>     Watermark width as % of the video width, 1-100 (default: 15)."
    echo "  --opacity <o>    0.1 to 1 (default: 1)."
    echo "  -h               Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools watermark -i clip.mp4 -w logo.png"
    echo "  video-tools watermark -i folder/ -w logo.png --position tr --opacity 0.6"
}

function watermark_single_file() {
    local input_path="$1" output_path="$2" image="$3" position="$4" margin="$5" size_pct="$6" opacity="$7"
    local base_name
    base_name=$(basename "$input_path")

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" watermarked "${base_name##*.}")

    local dims video_w wm_w
    dims=$(get_video_dimensions "$input_path")
    video_w="${dims%%,*}"
    [[ "$video_w" =~ ^[0-9]+$ ]] || { log_error "Could not read the video size of $base_name."; return 1; }
    wm_w=$(( video_w * size_pct / 100 ))
    wm_w=$(( wm_w / 2 * 2 ))
    [ "$wm_w" -lt 2 ] && wm_w=2

    local xy
    case "$position" in
        tl)     xy="${margin}:${margin}" ;;
        tr)     xy="W-w-${margin}:${margin}" ;;
        bl)     xy="${margin}:H-h-${margin}" ;;
        br)     xy="W-w-${margin}:H-h-${margin}" ;;
        center) xy="(W-w)/2:(H-h)/2" ;;
    esac

    local graph="[1:v]scale=${wm_w}:-1,format=rgba,colorchannelmixer=aa=${opacity}[wm];[0:v][wm]overlay=${xy}"

    log_info "Adding watermark to '$base_name' ($position, ${size_pct}% wide)..."

    if ! run_ffmpeg -p "$input_path" "$output_path" -i "$input_path" -i "$image" -filter_complex "$graph" $(vt_venc h264 18 fast) -c:a copy; then
        log_error "Watermark failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path" "position=$position"
}

function run_batch_process() {
    local input_path="$1"
    local output_path="$2"
    local image="$3"
    local position="${4:-br}"
    local margin="${5:-10}"
    local size_pct="${6:-15}"
    local opacity="${7:-1}"

    check_dependency "ffmpeg" "required"
    [ -n "$image" ] || die "A watermark image is required (-w <image>)."
    [ -f "$image" ] || die "Watermark image not found: $image"
    image=$(fix_path_for_wsl "$image")
    require_choice "Position (--position)" "$position" tl tr bl br center
    require_uint "Margin (--margin)" "$margin" 0 4096
    require_uint "Size (--size)" "$size_pct" 1 100
    require_number "Opacity (--opacity)" "$opacity" 0.1 1

    vt_run_inputs "$input_path" "$output_path" watermark_single_file "$image" "$position" "$margin" "$size_pct" "$opacity"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder to watermark:" || return
    local target="$SELECTED_PATH"

    local image
    read -e -p "Watermark image path: " image
    run_batch_process "$target" "" "$image"
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" IMAGE="" POSITION="br" MARGIN="10" SIZE="15" OPACITY="1"

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:o:w:h-:" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        o) OUTPUT="$OPTARG" ;;
        w) IMAGE="$OPTARG" ;;
        h) usage; exit 0 ;;
        -) case "$OPTARG" in
               position) POSITION="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               margin) MARGIN="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               size) SIZE="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               opacity) OPACITY="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$OUTPUT" "$IMAGE" "$POSITION" "$MARGIN" "$SIZE" "$OPACITY"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
