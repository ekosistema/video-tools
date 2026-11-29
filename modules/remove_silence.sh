#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to cut the silent parts out of a video (audio and picture).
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

MODULE_NAME="Remove Silence"
MODULE_DESCRIPTION="Cut silent sections out of a video, keeping audio and picture in sync."
MODULE_COMMAND="remove-silence"

# Above this many cuts the filter expression gets unwieldy: ask for a longer --min-silence
VT_MAX_SEGMENTS=400

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>           Input video file or folder (must have an audio track)."
    echo "  -o <output>          Output file (single file mode only)."
    echo "  --threshold <dB>     Level below which audio counts as silence, -80 to -10 (default: -35)."
    echo "  --min-silence <s>    Shortest silence to cut, 0.1 to 60 seconds (default: 0.5)."
    echo "  --padding <s>        Silence kept around speech, 0 to 5 seconds (default: 0.1)."
    echo "  -h                   Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools remove-silence -i lecture.mp4"
    echo "  video-tools remove-silence -i take.mp4 --threshold -40 --min-silence 1 -o tight.mp4"
}

# silence_keep_segments <detect-log> <duration> <padding>
# Prints "<cuts>" on the first line, then one "<start> <end>" line per part to keep.
function silence_keep_segments() {
    awk -v dur="$2" -v pad="$3" '
        /silence_start:/ { v = $0; sub(/.*silence_start: */, "", v); s = v + 0; open = 1 }
        /silence_end:/   { v = $0; sub(/.*silence_end: */, "", v); split(v, parts, " "); e = parts[1] + 0
                           if (open) { ns++; ss[ns] = s; se[ns] = e; open = 0 } }
        END {
            if (open) { ns++; ss[ns] = s; se[ns] = dur }
            cur = 0; cuts = 0; n = 0
            for (i = 1; i <= ns; i++) {
                lo = ss[i] + pad; hi = se[i] - pad
                if (hi - lo <= 0) continue
                if (lo - cur > 0.01) { n++; ks[n] = cur; ke[n] = lo }
                cur = hi; cuts++
            }
            if (dur - cur > 0.01) { n++; ks[n] = cur; ke[n] = dur }
            print cuts
            for (i = 1; i <= n; i++) printf "%.3f %.3f\n", ks[i], ke[i]
        }' "$1"
}

function remove_silence_single_file() {
    local input_path="$1" output_path="$2" threshold="$3" min_silence="$4" padding="$5"
    local base_name
    base_name=$(basename "$input_path")

    has_audio_stream "$input_path" || { log_error "$base_name has no audio track, so there is no silence to detect."; return 1; }

    local duration
    duration=$(get_duration_seconds "$input_path")
    [[ "$duration" =~ ^[0-9]+(\.[0-9]+)?$ ]] || { log_error "Could not read the duration of $base_name."; return 1; }

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" tight "${base_name##*.}")

    log_info "Detecting silence in '$base_name' (< ${threshold} dB for ${min_silence}s)..."
    vt_mktemp; local detect_log="$REPLY"
    ffmpeg -nostdin -hide_banner -i "$input_path" -vn -af "silencedetect=noise=${threshold}dB:d=${min_silence}" -f null - 2> "$detect_log"

    local plan cuts
    plan=$(silence_keep_segments "$detect_log" "$duration" "$padding")
    cuts=$(echo "$plan" | head -n 1)
    local -a segments
    mapfile -t segments < <(echo "$plan" | tail -n +2)

    if [ "$cuts" -eq 0 ]; then
        log_warning "No silence found in $base_name: nothing to remove."
        return 0
    fi
    if [ "${#segments[@]}" -eq 0 ]; then
        log_error "$base_name is silent at this threshold; try a lower --threshold."
        return 1
    fi
    if [ "${#segments[@]}" -gt "$VT_MAX_SEGMENTS" ]; then
        log_error "$base_name has ${#segments[@]} sections to keep; use a longer --min-silence or a lower --threshold."
        return 1
    fi

    # select keeps only the wanted time ranges of the picture and setpts closes the gaps. Audio goes through
    # asplit/atrim/concat instead of aselect: aselect does nothing in some ffmpeg 8.0 builds (Ubuntu's 8.0.1),
    # which left the audio at full length and out of sync.
    local expr="" seg afilter="" alabels="" i=0 n="${#segments[@]}" splits=""
    for seg in "${segments[@]}"; do
        expr+="${expr:+ + }between(t,${seg% *},${seg#* })"
        splits+="[s$i]"
        afilter+=";[s$i]atrim=start=${seg% *}:end=${seg#* },asetpts=PTS-STARTPTS[a$i]"
        alabels+="[a$i]"
        i=$((i + 1))
    done
    expr="${expr// /}"
    afilter="[0:a:0]asplit=${n}${splits}${afilter};${alabels}concat=n=${n}:v=0:a=1[aout]"

    local kept
    kept=$(printf '%s\n' "${segments[@]}" | awk '{ t += $2 - $1 } END { printf "%.1f", t }')
    log_info "Cutting $cuts silent section(s): keeping ${kept}s of ${duration}s."

    if ! run_ffmpeg -p "$input_path" "$output_path" -i "$input_path" \
        -filter_complex "$afilter" -vf "select='${expr}',setpts=N/FRAME_RATE/TB" \
        -map "0:v:0?" -map "[aout]" $(vt_venc h264 18 fast) -c:a aac -b:a 192k; then
        log_error "Removing silence failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path" "cuts=$cuts"
}

function run_batch_process() {
    local input_path="$1"
    local output_path="$2"
    local threshold="${3:--35}"
    local min_silence="${4:-0.5}"
    local padding="${5:-0.1}"

    check_dependency "ffmpeg" "required"
    require_number "Threshold (--threshold)" "$threshold" -80 -10
    require_number "Minimum silence (--min-silence)" "$min_silence" 0.1 60
    require_number "Padding (--padding)" "$padding" 0 5

    vt_run_inputs "$input_path" "$output_path" remove_silence_single_file "$threshold" "$min_silence" "$padding"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder:"
    if [ $? -ne 0 ]; then return; fi

    local threshold
    read -p "Silence threshold in dB (default -35): " threshold
    run_batch_process "$SELECTED_PATH" "" "${threshold:--35}" "0.5" "0.1"
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUT="" OUTPUT="" THRESHOLD="-35" MIN_SILENCE="0.5" PADDING="0.1"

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
               threshold) THRESHOLD="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               min-silence) MIN_SILENCE="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               padding) PADDING="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$OUTPUT" "$THRESHOLD" "$MIN_SILENCE" "$PADDING"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
