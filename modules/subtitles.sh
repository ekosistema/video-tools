#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to add subtitles to a video, as a selectable track or burned in.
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

MODULE_NAME="Subtitles"
MODULE_DESCRIPTION="Add an .srt/.vtt/.ass file to a video as a track, or burn it into the picture."
MODULE_COMMAND="subtitles"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>     Input video file or folder."
    echo "  -s <file>      Subtitle file (.srt, .vtt or .ass)."
    echo "  -o <output>    Output file (single file mode only)."
    echo "  --burn         Burn the subtitles into the picture (re-encodes the video)."
    echo "  --lang <code>  Language of the track, 2-3 letters (default: eng)."
    echo "  -h             Show this help message."
    echo ""
    echo "Without --burn the subtitles become a selectable track (mp4/mov/mkv/webm)"
    echo "and the video is not re-encoded."
    echo ""
    echo "Examples:"
    echo "  video-tools subtitles -i movie.mp4 -s movie.srt --lang spa"
    echo "  video-tools subtitles -i movie.mp4 -s movie.srt --burn -o hardsub.mp4"
}

function subtitles_single_file() {
    local input_path="$1" output_path="$2" sub_file="$3" burn="$4" lang="$5"
    local base_name ext
    base_name=$(basename "$input_path")
    ext="${base_name##*.}"
    ext=$(echo "$ext" | tr '[:upper:]' '[:lower:]')

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" subtitled "$ext")

    if [ "$burn" = "1" ]; then
        # The subtitles filter needs a plain path: copy the file to a safe temporary name
        # so quotes, colons or commas in the original name cannot break the filter.
        local sub_ext="${sub_file##*.}"
        vt_mktemp -d
        local safe="$REPLY/subs.${sub_ext}"
        cp "$sub_file" "$safe" || { log_error "Could not read $sub_file"; return 1; }

        log_info "Burning subtitles into '$base_name'..."
        if ! run_ffmpeg -p "$input_path" "$output_path" -i "$input_path" -vf "subtitles=${safe}" $(vt_venc h264 18 fast) -c:a copy; then
            log_error "Burning subtitles failed for $base_name (does this ffmpeg have libass? see 'video-tools doctor')."
            return 1
        fi
    else
        local codec
        case "$ext" in
            mp4|mov|m4v) codec="mov_text" ;;
            mkv)         codec="srt" ;;
            webm)        codec="webvtt" ;;
            *)
                log_error "Cannot add a subtitle track to .$ext files; use --burn or an mp4/mkv/webm input."
                return 1 ;;
        esac

        log_info "Adding subtitle track ($lang) to '$base_name'..."
        if ! run_ffmpeg "$output_path" -i "$input_path" -i "$sub_file" -map 0:v -map "0:a?" -map 1:0 -c copy -c:s "$codec" -metadata:s:s:0 "language=$lang"; then
            log_error "Adding subtitles failed for $base_name."
            return 1
        fi
    fi
    vt_report_ok "$input_path" "$output_path" "subtitles=$(basename "$sub_file")"
}

function run_batch_process() {
    local input_path="$1"
    local output_path="$2"
    local sub_file="$3"
    local burn="${4:-0}"
    local lang="${5:-eng}"

    check_dependency "ffmpeg" "required"
    [ -n "$sub_file" ] || die "A subtitle file is required (-s <file>)."
    [ -f "$sub_file" ] || die "Subtitle file not found: $sub_file"
    sub_file=$(fix_path_for_wsl "$sub_file")
    require_choice "Subtitle format" "$(echo "${sub_file##*.}" | tr '[:upper:]' '[:lower:]')" srt vtt ass
    [[ "$lang" =~ ^[a-z]{2,3}$ ]] || die "Language (--lang) must be a 2-3 letter code like eng or spa (got '$lang')."

    vt_run_inputs "$input_path" "$output_path" subtitles_single_file "$sub_file" "$burn" "$lang"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder:" || return
    local target="$SELECTED_PATH"

    local sub burn
    read -e -p "Subtitle file (.srt/.vtt/.ass): " sub
    read -p "Burn into the picture? (y/N): " burn
    run_batch_process "$target" "" "$sub" "$([ "$burn" = "y" ] && echo 1 || echo 0)" "eng"
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" SUBS="" BURN="0" LANGCODE="eng"

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:o:s:h-:" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        o) OUTPUT="$OPTARG" ;;
        s) SUBS="$OPTARG" ;;
        h) usage; exit 0 ;;
        -) case "$OPTARG" in
               burn) BURN="1" ;;
               lang) LANGCODE="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$OUTPUT" "$SUBS" "$BURN" "$LANGCODE"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
