#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to normalize loudness (EBU R128) in two passes.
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

MODULE_NAME="Normalize Audio"
MODULE_DESCRIPTION="Normalize loudness to a target LUFS (EBU R128, two-pass, video is not re-encoded)."
MODULE_COMMAND="normalize-audio"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>          Input video/audio file or folder."
    echo "  -o <output>         Output file (single file mode only)."
    echo "  --target <LUFS>     Integrated loudness, -70 to -5 (default: -16)."
    echo "  --true-peak <dB>    Maximum true peak, -9 to 0 (default: -1.5)."
    echo "  --lra <LU>          Loudness range, 1 to 50 (default: 11)."
    echo "  -h                  Show this help message."
    echo ""
    echo "Targets: -16 for web/podcasts, -23 for broadcast, -14 for streaming platforms."
    echo ""
    echo "Examples:"
    echo "  video-tools normalize-audio -i interview.mp4"
    echo "  video-tools normalize-audio -i folder/ --target -23"
}

# loudnorm_value <json-text> <key>: value of "key" : "value" in loudnorm's JSON summary
function loudnorm_value() {
    printf '%s\n' "$1" | sed -n "s/.*\"$2\" *: *\"\([^\"]*\)\".*/\1/p" | tail -n 1
}

function normalize_single_file() {
    local input_path="$1" output_path="$2" target="$3" true_peak="$4" lra="$5"
    local base_name ext
    base_name=$(basename "$input_path")
    ext="${base_name##*.}"

    has_audio_stream "$input_path" || { log_error "$base_name has no audio track."; return 1; }

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" normalized "$ext")

    local measured_i="0" measured_tp="0" measured_lra="0" measured_thresh="0" offset="0"
    if [ "$DRY_RUN" != "1" ]; then
        log_info "Pass 1/2: measuring loudness of '$base_name'..."
        local report
        report=$(ffmpeg -nostdin -hide_banner -i "$input_path" -vn -af "loudnorm=I=${target}:TP=${true_peak}:LRA=${lra}:print_format=json" -f null - 2>&1)
        measured_i=$(loudnorm_value "$report" input_i)
        measured_tp=$(loudnorm_value "$report" input_tp)
        measured_lra=$(loudnorm_value "$report" input_lra)
        measured_thresh=$(loudnorm_value "$report" input_thresh)
        offset=$(loudnorm_value "$report" target_offset)

        local v
        for v in "$measured_i" "$measured_tp" "$measured_lra" "$measured_thresh" "$offset"; do
            if ! [[ "$v" =~ ^-?[0-9]+(\.[0-9]+)?$ ]]; then
                log_error "Could not measure the loudness of $base_name (is the audio silent?)."
                return 1
            fi
        done
        log_info "Measured ${measured_i} LUFS, peak ${measured_tp} dBTP; target ${target} LUFS."
    fi

    # Linear mode keeps the dynamics: only the gain changes, using the pass-1 measurements
    local af="loudnorm=I=${target}:TP=${true_peak}:LRA=${lra}:measured_I=${measured_i}:measured_TP=${measured_tp}:measured_LRA=${measured_lra}:measured_thresh=${measured_thresh}:offset=${offset}:linear=true"

    local acodec=(-c:a aac -b:a 192k)
    case "$(echo "$ext" | tr '[:upper:]' '[:lower:]')" in
        wav)  acodec=(-c:a pcm_s16le) ;;
        mp3)  acodec=(-c:a libmp3lame -b:a 192k) ;;
        flac) acodec=(-c:a flac) ;;
    esac

    log_info "Pass 2/2: applying gain to '$base_name'..."
    if ! run_ffmpeg -p "$input_path" "$output_path" -i "$input_path" -map "0:v?" -map 0:a -af "$af" -c:v copy "${acodec[@]}"; then
        log_error "Normalization failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path" "target=$target" "measured=$measured_i"
}

function run_batch_process() {
    local input_path="$1"
    local output_path="$2"
    local target="${3:--16}"
    local true_peak="${4:--1.5}"
    local lra="${5:-11}"

    check_dependency "ffmpeg" "required"
    require_number "Target (--target)" "$target" -70 -5
    require_number "True peak (--true-peak)" "$true_peak" -9 0
    require_number "LRA (--lra)" "$lra" 1 50

    vt_run_inputs "$input_path" "$output_path" normalize_single_file "$target" "$true_peak" "$lra"
}

function run_interactive_menu() {
    select_file_or_folder "Select a file or folder to normalize:"
    if [ $? -ne 0 ]; then return; fi

    local target
    read -p "Target loudness in LUFS (default -16): " target
    run_batch_process "$SELECTED_PATH" "" "${target:--16}" "-1.5" "11"
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" TARGET="-16" TRUE_PEAK="-1.5" LRA="11"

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
               target) TARGET="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               true-peak) TRUE_PEAK="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               lra) LRA="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$OUTPUT" "$TARGET" "$TRUE_PEAK" "$LRA"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
