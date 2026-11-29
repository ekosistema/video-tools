#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to split videos into smaller segments.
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

MODULE_NAME="Split Video"
MODULE_DESCRIPTION="Split a video into segments (approx. 30s by default)."
MODULE_COMMAND="split"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Input video file or folder."
    echo "  -t <seconds>  Segment duration (default: 30)."
    echo "  --by-size <s> Split so each part is about <s> big (e.g. 25M, 1G), for upload limits."
    echo "  --scenes      Cut at scene changes instead of fixed lengths (re-encodes)."
    echo "  --threshold <n>  Scene sensitivity 0.05-0.95, lower finds more cuts (default: 0.4)."
    echo "  -h            Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools split -i video.mp4 -t 30"
    echo "  video-tools split -i folder/"
    echo "  video-tools split -i movie.mp4 --by-size 25M"
    echo "  video-tools split -i interview.mp4 --scenes --threshold 0.3"
    echo ""
    echo "Note: Output clips are saved in a subdirectory named '<filename>_clips'."
}

function split_single_file() {
    local input_path="$1" output_path="$2" time_arg="${3:-30}" by_size="$4" scenes="$5" threshold="${6:-0.4}"
    local base_name name ext outdir
    base_name=$(basename "$input_path")
    name="${base_name%.*}"
    ext="${base_name##*.}"
    outdir="${CONFIG_OUTPUT_DIR:-$(dirname "$input_path")}/${name}_clips"
    # "%" starts a format specifier in the segment pattern: double it inside names and paths
    local pattern="${outdir//%/%%}/${name//%/%%}_clip_%03d.${ext//%/%%}"

    [ "$DRY_RUN" = "1" ] || mkdir -p "$outdir"

    local args=(-i "$input_path")

    if [ "$scenes" = "1" ]; then
        log_info "Detecting scene changes in '$base_name' (threshold $threshold)..."
        local report times
        report=$(ffmpeg -nostdin -hide_banner -i "$input_path" -an -vf "select='gt(scene,${threshold})',showinfo" -f null - 2>&1)
        times=$(printf '%s\n' "$report" | sed -n 's/.*pts_time:\([0-9.]*\).*/\1/p' | paste -sd, -)
        if [ -z "$times" ]; then
            log_warning "No scene changes found in $base_name: try a lower --threshold."
            [ "$DRY_RUN" = "1" ] || rmdir "$outdir" 2>/dev/null
            return 0
        fi
        log_info "Found $(echo "$times" | tr ',' '\n' | wc -l | tr -d ' ') cut point(s); re-encoding so cuts land exactly on the scenes."
        # Keyframes are forced at the cut points so every part starts cleanly
        args+=($(vt_venc h264 18 fast) -c:a aac -b:a 192k -force_key_frames "$times" -f segment -segment_times "$times" -reset_timestamps 1)
    else
        if [ -n "$by_size" ]; then
            local duration size_bytes target_bytes
            duration=$(get_duration_seconds "$input_path")
            size_bytes=$(vt_file_size "$input_path")
            target_bytes=$(( $(size_to_kb "$by_size") * 1024 ))
            if ! [[ "$duration" =~ ^[0-9]+(\.[0-9]+)?$ ]] || [ "$size_bytes" -le 0 ]; then
                log_error "Could not read size and duration of $base_name."
                return 1
            fi
            # Parts are cut on keyframes, so the size per part is approximate
            time_arg=$(awk -v d="$duration" -v s="$size_bytes" -v t="$target_bytes" 'BEGIN { x = int(d * t / s); if (x < 1) x = 1; print x }')
            log_info "Aiming for about $by_size per part: segments of ~${time_arg}s."
        fi
        args+=(-c copy -dn -map 0 -f segment -segment_time "$time_arg" -reset_timestamps 1)
    fi

    log_info "Splitting '$base_name'..."

    # The segment muxer writes many files itself, so no single output is managed here
    if ! run_ffmpeg "" "${args[@]}" "$pattern"; then
        log_error "Splitting failed for $base_name."
        return 1
    fi
    [ "$DRY_RUN" = "1" ] && return 0
    log_success "Clips saved: $outdir ($(ls "$outdir" | wc -l | tr -d ' ') files)"
    [ "$JSON_MODE" -eq 1 ] && json_result "ok" "module=split" "input=$input_path" "output=$outdir"
    [ "$PIPE_MODE" -eq 1 ] && echo "$outdir"
    return 0
}

function run_batch_process() {
    local input_path="$1"
    local time_arg="${2:-30}"
    local by_size="$3"
    local scenes="${4:-0}"
    local threshold="${5:-0.4}"

    check_dependency "ffmpeg" "required"
    require_uint "Fragment length" "$time_arg" 1 86400
    [ -z "$by_size" ] || is_size_value "$by_size" || die "Size (--by-size) must look like 25M or 1G (got '$by_size')."
    [ "$scenes" = "1" ] && require_number "Threshold (--threshold)" "$threshold" 0.05 0.95
    [ "$scenes" = "1" ] && [ -n "$by_size" ] && die "Use either --scenes or --by-size, not both."

    vt_run_inputs "$input_path" "" split_single_file "$time_arg" "$by_size" "$scenes" "$threshold"
}

function run_interactive_menu() {
  select_file_or_folder "Select a video file or folder to split:"
  if [ $? -ne 0 ]; then return; fi
  
  local duration
  read -p "Enter segment duration in seconds (default 30): " duration
  duration=${duration:-30}

  if ! [[ "$duration" =~ ^[0-9]+$ ]] || [ "$duration" -lt 1 ]; then
    log_error "Duration must be a positive number."
    return
  fi

  run_batch_process "$SELECTED_PATH" "$duration"
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" TIME="" BY_SIZE="" SCENES="0" THRESHOLD="0.4"

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:t:h-:" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        t) TIME="$OPTARG" ;;
        h) usage; exit 0 ;;
        -) case "$OPTARG" in
               by-size) BY_SIZE="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               scenes) SCENES="1" ;;
               threshold) THRESHOLD="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        if [ -n "$TIME" ] && (! [[ "$TIME" =~ ^[0-9]+$ ]] || [ "$TIME" -lt 1 ]); then
            echo "Error: -t must be a positive number." >&2
            usage
            exit 1
        fi
        run_batch_process "$INPUT" "$TIME" "$BY_SIZE" "$SCENES" "$THRESHOLD"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
