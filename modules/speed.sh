#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to change video playback speed (slow-mo / fast-forward).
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

MODULE_NAME="Change Speed"
MODULE_DESCRIPTION="Slow-motion or fast-forward (0.1x to 10x speed)."
MODULE_COMMAND="speed"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Input video file or folder."
    echo "  -f <factor>   Speed factor (0.1 = slow, 2.0 = 2x fast, default: 2)."
    echo "  -o <output>   Output file (single file mode only)."
    echo "  -h            Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools speed -i video.mp4 -f 0.5 -o slowmo.mp4"
    echo "  video-tools speed -i video.mp4 -f 2 -o fast.mp4"
}

# Returns 0 if $1 is a number between 0.1 and 10 (no bc dependency).
function speed_factor_valid() {
    local f="$1"
    [[ "$f" =~ ^[0-9]+(\.[0-9]+)?$ ]] || return 1
    awk -v f="$f" 'BEGIN { exit !(f >= 0.1 && f <= 10) }'
}

# Prints the atempo filter chain equivalent to an arbitrary factor.
# atempo only accepts 0.5-2.0 per stage: 4 => "atempo=2.0,atempo=2.0", 0.25 => "atempo=0.5,atempo=0.5".
function build_atempo_chain() {
    awk -v f="$1" 'BEGIN {
        chain = ""
        while (f > 2.0)  { chain = chain "atempo=2.0,"; f = f / 2.0 }
        while (f < 0.5)  { chain = chain "atempo=0.5,"; f = f / 0.5 }
        printf "%satempo=%.4f", chain, f
    }'
}

function speed_single_file() {
    local input_path="$1" output_path="$2" factor="$3"
    local base_name
    base_name=$(basename "$input_path")

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" speed "${base_name##*.}")

    log_info "Changing speed of '$base_name' by factor $factor..."

    # Video: setpts=PTS/factor (factor 2 => twice as fast).
    # Audio: atempo=factor (same direction), chained when outside the 0.5-2.0 range.
    local filter_complex="[0:v]setpts=PTS/${factor}[v]"
    local map_args=(-map "[v]")
    if ffprobe -v error -select_streams a -show_entries stream=codec_type -of csv=p=0 "$input_path" 2>/dev/null | grep -q "audio"; then
        filter_complex="$filter_complex;[0:a]$(build_atempo_chain "$factor")[a]"
        map_args+=(-map "[a]")
    fi

    if ! run_ffmpeg -p "$input_path" "$output_path" -i "$input_path" -filter_complex "$filter_complex" "${map_args[@]}" $(vt_venc h264 18 fast); then
        log_error "Speed change failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path" "factor=$factor"
}

function run_batch_process() {
    local input_path="$1"
    local factor="${2:-2.0}"
    local output_path="$3"

    check_dependency "ffmpeg" "required"
    speed_factor_valid "$factor" || die "Factor must be a number between 0.1 and 10 (got '$factor')."

    vt_run_inputs "$input_path" "$output_path" speed_single_file "$factor"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder to change speed:"
    if [ $? -ne 0 ]; then return; fi

    local factor
    read -p "Enter speed factor (0.1-10, default 2): " factor
    factor=${factor:-2.0}

    if ! speed_factor_valid "$factor"; then
        log_error "Factor must be between 0.1 and 10."
        return
    fi

    run_batch_process "$SELECTED_PATH" "$factor" ""
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" FACTOR=""

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:f:o:h" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        f) FACTOR="$OPTARG" ;;
        o) OUTPUT="$OPTARG" ;;
        h) usage; exit 0 ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$FACTOR" "$OUTPUT"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
