#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to show readable media information (ffprobe).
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

MODULE_NAME="Media Info"
MODULE_DESCRIPTION="Show codec, resolution, frame rate, duration and size of media files."
MODULE_COMMAND="info"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>    Media file or folder."
    echo "  -h            Show this help message."
    echo ""
    echo "Use the global --json flag for machine-readable output."
    echo ""
    echo "Examples:"
    echo "  video-tools info -i video.mp4"
    echo "  video-tools --json info -i folder/"
}

# Read-only: <output> is accepted for the shared contract but never used.
function info_single_file() {
    local input_path="$1"
    local base_name
    base_name=$(basename "$input_path")

    local probe
    probe=$(ffprobe -v error \
        -show_entries format=format_name,duration,size,bit_rate:stream=codec_type,codec_name,width,height,r_frame_rate,sample_rate,channels \
        -of default=noprint_wrappers=0 "$input_path" 2>/dev/null) || {
        log_error "Could not read $base_name (is it a valid media file?)"
        return 1
    }

    local section="" line key val
    local fmt_name="" duration="" size="" bitrate=""
    local v_codec="" v_w="" v_h="" v_fps="" a_codec="" a_rate="" a_ch=""
    local stype="" scodec="" sw="" sh="" sfps="" srate="" sch=""
    while IFS= read -r line; do
        case "$line" in
            "[STREAM]") section=stream; stype=""; scodec=""; sw=""; sh=""; sfps=""; srate=""; sch="" ;;
            "[/STREAM]")
                if [ "$stype" = "video" ] && [ -z "$v_codec" ]; then
                    v_codec="$scodec"; v_w="$sw"; v_h="$sh"
                    v_fps=$(awk -F/ -v r="$sfps" 'BEGIN { split(r, a, "/"); if (a[2] > 0) printf "%.2f", a[1] / a[2]; else printf "%s", r }')
                elif [ "$stype" = "audio" ] && [ -z "$a_codec" ]; then
                    a_codec="$scodec"; a_rate="$srate"; a_ch="$sch"
                fi
                section="" ;;
            "[FORMAT]") section=format ;;
            "[/FORMAT]") section="" ;;
            *=*)
                key="${line%%=*}"; val="${line#*=}"
                if [ "$section" = "stream" ]; then
                    case "$key" in
                        codec_type) stype="$val" ;; codec_name) scodec="$val" ;;
                        width) sw="$val" ;; height) sh="$val" ;;
                        r_frame_rate) sfps="$val" ;; sample_rate) srate="$val" ;; channels) sch="$val" ;;
                    esac
                elif [ "$section" = "format" ]; then
                    case "$key" in
                        format_name) fmt_name="$val" ;; duration) duration="$val" ;;
                        size) size="$val" ;; bit_rate) bitrate="$val" ;;
                    esac
                fi ;;
        esac
    done <<< "$probe"

    if [ "$JSON_MODE" -eq 1 ]; then
        json_result "ok" "module=info" "file=$input_path" "format=$fmt_name" "duration=$duration" "size=$size" \
            "bitrate=$bitrate" "video_codec=$v_codec" "width=$v_w" "height=$v_h" "fps=$v_fps" \
            "audio_codec=$a_codec" "sample_rate=$a_rate" "channels=$a_ch"
        return 0
    fi

    local dur_text="unknown"
    [[ "$duration" =~ ^[0-9.]+$ ]] && dur_text=$(awk -v d="$duration" 'BEGIN { printf "%02d:%02d:%02d (%.1fs)", d / 3600, (d % 3600) / 60, d % 60, d }')
    local br_text="n/a"
    [[ "$bitrate" =~ ^[0-9]+$ ]] && br_text="$((bitrate / 1000)) kb/s"

    echo ""
    echo -e "  ${BOLD}${base_name}${NC}"
    printf '  %-10s %s\n' "Format" "${fmt_name:-unknown}"
    printf '  %-10s %s\n' "Duration" "$dur_text"
    printf '  %-10s %s, %s\n' "Size" "$(human_size "${size:-0}")" "$br_text"
    if [ -n "$v_codec" ]; then
        printf '  %-10s %s %sx%s @ %s fps\n' "Video" "$v_codec" "$v_w" "$v_h" "${v_fps:-?}"
    else
        printf '  %-10s %s\n' "Video" "none"
    fi
    if [ -n "$a_codec" ]; then
        printf '  %-10s %s, %s Hz, %s ch\n' "Audio" "$a_codec" "${a_rate:-?}" "${a_ch:-?}"
    else
        printf '  %-10s %s\n' "Audio" "none"
    fi
    return 0
}

function run_batch_process() {
    local input_path="$1"

    check_dependency "ffprobe" "required"

    vt_run_inputs "$input_path" "" info_single_file
}

function run_interactive_menu() {
    select_file_or_folder "Select a media file or folder to inspect:"
    if [ $? -ne 0 ]; then return; fi

    run_batch_process "$SELECTED_PATH"
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT=""

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:h" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        h) usage; exit 0 ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
