#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0 — Module Template
# Copyright (C) 2025 CeleroLab
#
# Description: Template for creating new Video Tools modules.
# Copy this file, rename it, and follow the comments below.
#
# What the shared library (lib/module_common.sh) already gives you:
#   vt_run_inputs     file-or-folder handling, --parallel, failure counting
#   run_ffmpeg        --dry-run, progress bar, atomic output, readable errors
#   vt_default_output output naming (honours the configured output-dir)
#   vt_report_ok      success log, --json, --pipe, history
#   require_uint / require_time / require_choice   input validation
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

# ── Module metadata (required) ────────────────────────────────────────────────
# bin/video-tools extracts these with a single grep, so keep each on one line,
# in double quotes, with no quotes inside the value.
# MODULE_COMMAND must be kebab-case (e.g. "my-feature").

MODULE_NAME="My Feature"
MODULE_DESCRIPTION="Describe what this module does in one line."
MODULE_COMMAND="my-feature"

# ── Usage (required) ──────────────────────────────────────────────────────────

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Input file or folder."
    echo "  -o <output>   Output file (single file mode only)."
    echo "  -h            Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools $MODULE_COMMAND -i input.mp4 -o output.mp4"
}

# ── Core logic ────────────────────────────────────────────────────────────────

# Called once per file. Contract: <input> <output-or-empty> [options...].
# Return 0 on success and non-zero on failure (do not exit).
function my_feature_single_file() {
    local input_path="$1" output_path="$2"
    local base_name
    base_name=$(basename "$input_path")

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" myfeature "${base_name##*.}")

    log_info "Processing $base_name..."

    # Replace with your ffmpeg arguments. Do NOT pass the output file, -y or -v:
    # run_ffmpeg appends the output (as a temp file), handles overwrite and errors.
    # Use -p <input> to get a progress bar, or an empty output ("") when the
    # arguments already contain their own outputs (segments, image sequences).
    if ! run_ffmpeg -p "$input_path" "$output_path" -i "$input_path" -c copy; then
        log_error "Failed: $base_name"
        return 1
    fi
    vt_report_ok "$input_path" "$output_path"
}

# Validate options here, then delegate. Interactive menu and CLI both land here.
function run_batch_process() {
    local input_path="$1"
    local output_path="$2"

    check_dependency "ffmpeg" "required"

    vt_run_inputs "$input_path" "$output_path" my_feature_single_file
}

# ── Interactive menu handler (for video-tools without args) ───────────────────

function run_interactive_menu() {
    select_file_or_folder "Select a file or folder to process:"
    if [ $? -ne 0 ]; then return; fi

    run_batch_process "$SELECTED_PATH" ""
}

function module_run() {
    run_interactive_menu
}

# ── CLI arg parser (for headless / subcommand mode) ───────────────────────────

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
        vt_status   # exit status: non-zero if any file failed
    else
        vt_no_input_fallback
    fi
}

# ── Guard: only run when executed directly, not when sourced ──────────────────

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
