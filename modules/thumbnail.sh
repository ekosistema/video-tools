#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to extract thumbnail frames from videos.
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

MODULE_NAME="Generate Thumbnail"
MODULE_DESCRIPTION="Extract thumbnail frame(s) from video at a given timestamp."
MODULE_COMMAND="thumbnail"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Input video file or folder."
    echo "  -t <time>     Timestamp to capture (e.g. 00:30, 10, default: middle)."
    echo "  -s <size>     Output size (e.g. 320x240, default: original)."
    echo "  -o <output>   Output file (single file mode only)."
    echo "  --count <N>   Extract N evenly-spaced thumbnails (default: 1)."
    echo "  --format      Output format (jpg, png, default: jpg)."
    echo "  -h            Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools thumbnail -i video.mp4 -t 00:30 -o thumb.jpg"
    echo "  video-tools thumbnail -i video.mp4 --count 5"
}

function thumbnail_single_file() {
    local input_path="$1" output_path="$2" timestamp="$3" size="$4" count="$5" format="${6:-jpg}"
    local base_name name duration
    base_name=$(basename "$input_path")
    name="${base_name%.*}"
    duration=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$input_path" 2>/dev/null | cut -d. -f1)
    [[ "$duration" =~ ^[0-9]+$ ]] || duration=2

    local size_args=()
    [ -n "$size" ] && size_args=(-s "$size")

    if [ "$count" -gt 1 ]; then
        local outdir="${CONFIG_OUTPUT_DIR:-$(dirname "$input_path")}/${name}_thumbnails"
        [ "$DRY_RUN" = "1" ] || mkdir -p "$outdir"
        local interval=$((duration / count))
        [ "$interval" -lt 1 ] && interval=1

        log_info "Extracting $count thumbnails from '$base_name'..."

        # Many output files: the image2 muxer writes them itself, so nothing is renamed here
        if ! run_ffmpeg "" -i "$input_path" -vf "fps=1/$interval" -frames:v "$count" "${size_args[@]}" "${outdir//%/%%}/${name//%/%%}_thumb_%03d.$format"; then
            log_error "Thumbnail extraction failed for $base_name."
            return 1
        fi
        [ "$DRY_RUN" = "1" ] && return 0
        log_success "Thumbnails saved: $outdir"
        [ "$JSON_MODE" -eq 1 ] && json_result "ok" "module=thumbnail" "input=$input_path" "output=$outdir" "count=$count"
        [ "$PIPE_MODE" -eq 1 ] && echo "$outdir"
        return 0
    fi

    if [ -z "$timestamp" ]; then
        timestamp=$((duration / 2))
        [ "$timestamp" -lt 1 ] && timestamp=1
    fi
    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" thumb "$format")

    log_info "Extracting thumbnail from '$base_name' at $timestamp..."

    if ! run_ffmpeg "$output_path" -i "$input_path" -ss "$timestamp" -frames:v 1 "${size_args[@]}"; then
        log_error "Thumbnail extraction failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path" "timestamp=$timestamp"
}

function run_batch_process() {
    local input_path="$1"
    local timestamp="$2"
    local size="$3"
    local output_path="$4"
    local count="${5:-1}"
    local format="${6:-jpg}"

    check_dependency "ffmpeg" "required"
    [ -z "$timestamp" ] || require_time "Timestamp (-t)" "$timestamp"
    timestamp=$(normalize_time "$timestamp")
    [ -z "$size" ] || [[ "$size" =~ ^[0-9]+x[0-9]+$ ]] || die "Size (-s) must look like 640x360 (got '$size')."
    require_uint "Count (--count)" "$count" 1 1000
    require_choice "Format (--format)" "$format" jpg jpeg png bmp webp

    vt_run_inputs "$input_path" "$output_path" thumbnail_single_file "$timestamp" "$size" "$count" "$format"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder for thumbnails:"
    if [ $? -ne 0 ]; then return; fi

    local count
    read -p "Number of thumbnails (default 1): " count
    count=${count:-1}

    if [ "$count" -eq 1 ]; then
        local timestamp
        read -p "Timestamp (e.g. 00:30, empty = middle): " timestamp
        run_batch_process "$SELECTED_PATH" "$timestamp" "" "" "1" "jpg"
    else
        run_batch_process "$SELECTED_PATH" "" "" "" "$count" "jpg"
    fi
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" TIMESTAMP="" SIZE="" COUNT="1" FORMAT="jpg"

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:t:s:o:h-:" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        t) TIMESTAMP="$OPTARG" ;;
        s) SIZE="$OPTARG" ;;
        o) OUTPUT="$OPTARG" ;;
        h) usage; exit 0 ;;
        -) case "$OPTARG" in
               count) COUNT="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               format) FORMAT="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    [ -z "$COUNT" ] && COUNT="1"
    [ -z "$FORMAT" ] && FORMAT="jpg"

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$TIMESTAMP" "$SIZE" "$OUTPUT" "$COUNT" "$FORMAT"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
