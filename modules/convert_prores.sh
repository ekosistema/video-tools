#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to convert ProRes files to MP4.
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

MODULE_NAME="Convert ProRes to MP4"
MODULE_DESCRIPTION="Convert Apple ProRes (.mov) to high-quality H.264 .mp4."
MODULE_COMMAND="convert-prores"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Input ProRes file or folder."
    echo "  -o <output>   Output MP4 file (single file mode only)."
    echo "  -h            Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools convert-prores -i input.mov -o output.mp4"
    echo "  video-tools convert-prores -i folder/"
}

function convert_single_file() {
    local input_path="$1" output_path="$2"
    local ext
    ext=$(echo "${input_path##*.}" | tr '[:upper:]' '[:lower:]')
    if [ "$ext" != "mov" ]; then
        log_warning "Skipping $input_path: Not a .mov file."
        return 0
    fi

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" converted mp4)

    log_info "Converting $(basename "$input_path")..."

    if ! run_ffmpeg -p "$input_path" "$output_path" -i "$input_path" $(vt_venc h264 18 slow) -c:a aac -b:a 192k; then
        log_error "Conversion failed for $input_path"
        return 1
    fi
    vt_report_ok "$input_path" "$output_path"
}

function run_batch_process() {
    local input_path="$1"
    local output_path="$2"

    check_dependency "ffmpeg" "required"

    # Folder mode only looks at .mov files (shadows the global list for this call)
    local VT_EXTENSIONS=(mov)
    vt_run_inputs "$input_path" "$output_path" convert_single_file
}

function run_interactive_menu() {
  select_file_or_folder "Select a .mov (ProRes) file or folder:"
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
