#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to stabilize shaky video using vidstab.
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

MODULE_NAME="Stabilize Video"
MODULE_DESCRIPTION="Stabilize shaky video using ffmpeg vidstab (2-pass)."
MODULE_COMMAND="stabilize"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Input video file or folder."
    echo "  -o <output>   Output stabilized file (single file mode)."
    echo "  --shakiness   Shakiness level 1-10 (default: 5)."
    echo "  --accuracy    Accuracy level 1-15 (default: 10)."
    echo "  --smoothing   Smoothing window 1-30 (default: 10)."
    echo "  -h            Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools stabilize -i shaky.mp4 -o smooth.mp4"
    echo "  video-tools stabilize -i folder/"
}

function stabilize_single_file() {
    local input_path="$1" output_path="$2" shakiness="$3" accuracy="$4" smoothing="$5"
    local base_name
    base_name=$(basename "$input_path")

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" stabilized "${base_name##*.}")

    vt_mktemp -d
    local transforms_file="$REPLY/transforms.trf"

    log_info "Pass 1/2: Analyzing motion in '$base_name' (shakiness=$shakiness)..."
    if ! run_ffmpeg "" -i "$input_path" -vf "vidstabdetect=shakiness=$shakiness:accuracy=$accuracy:result=$transforms_file" -f null -; then
        log_error "Stabilization analysis failed for $base_name (is ffmpeg built with libvidstab?)."
        return 1
    fi

    log_info "Pass 2/2: Applying stabilization (smoothing=$smoothing)..."
    if ! run_ffmpeg -p "$input_path" "$output_path" -i "$input_path" -vf "vidstabtransform=smoothing=$smoothing:input=$transforms_file" -c:a copy; then
        log_error "Stabilization failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path"
}

function run_batch_process() {
    local input_path="$1"
    local output_path="$2"
    local shakiness="${3:-5}"
    local accuracy="${4:-10}"
    local smoothing="${5:-10}"

    check_dependency "ffmpeg" "required"
    require_uint "Shakiness" "$shakiness" 1 10
    require_uint "Accuracy" "$accuracy" 1 15
    require_uint "Smoothing" "$smoothing" 0 1000

    vt_run_inputs "$input_path" "$output_path" stabilize_single_file "$shakiness" "$accuracy" "$smoothing"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder to stabilize:"
    if [ $? -ne 0 ]; then return; fi

    local shakiness
    read -p "Shakiness level (1-10, default 5): " shakiness
    shakiness=${shakiness:-5}

    run_batch_process "$SELECTED_PATH" "" "$shakiness" "10" "10"
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" SHAKINESS="5" ACCURACY="10" SMOOTHING="10"

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:o:h-:" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        o) OUTPUT="$OPTARG" ;;
        h) usage; exit 0 ;;
        -) case "$OPTARG" in
               shakiness) SHAKINESS="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               accuracy) ACCURACY="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               smoothing) SMOOTHING="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$OUTPUT" "$SHAKINESS" "$ACCURACY" "$SMOOTHING"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
