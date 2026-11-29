#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to merge multiple video files into one.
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

MODULE_NAME="Merge Videos"
MODULE_DESCRIPTION="Merge multiple videos into one file."
MODULE_COMMAND="merge"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <path>    Input file or folder (can be specified multiple times)."
    echo "  -o <output>  Output merged filename."
    echo "  --reencode   Normalize resolution, frame rate and codecs so any mix of videos can be merged."
    echo "  -h           Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools merge -i folder/ -o output.mp4"
    echo "  video-tools merge -i part1.mp4 -i part2.mp4 -o output.mp4"
    echo "  video-tools merge -i part1.mp4 -i folder/ -o output.mp4"
    echo "  video-tools merge -i phone.mov -i camera.mkv --reencode -o mixed.mp4"
}

function resolve_merge_inputs() {
    local -n result_ref=$1
    shift
    local item f
    local found=()

    for item in "$@"; do
        item=$(fix_path_for_wsl "$item")
        if [ -d "$item" ]; then
            vt_collect_files found "$item"
            result_ref+=("${found[@]}")
        elif [ -f "$item" ]; then
            result_ref+=("$item")
        else
            log_warning "Skipping '$item': path not found."
        fi
    done
}

# merge_signature <file>: codec, size and frame rate of the video plus codec and rate of the audio
function merge_signature() {
    local v a
    v=$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height,r_frame_rate -of csv=p=0 "$1" 2>/dev/null | head -n 1)
    a=$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name,sample_rate,channels -of csv=p=0 "$1" 2>/dev/null | head -n 1)
    echo "${v}|${a}"
}

# merge_reencode <output> <files...>: concat filter after normalizing every input
function merge_reencode() {
    local output_path="$1"
    shift
    local files=("$@") n=${#files[@]} i

    local dims w h fps
    dims=$(get_video_dimensions "${files[0]}")
    w=$(( ${dims%%,*} / 2 * 2 ))
    h=$(( ${dims##*,} / 2 * 2 ))
    fps=$(get_video_fps "${files[0]}")
    [[ "$fps" =~ ^[0-9]+(\.[0-9]+)?$ ]] && awk -v f="$fps" 'BEGIN { exit !(f > 0) }' || fps=30
    [ "$w" -ge 2 ] && [ "$h" -ge 2 ] || { log_error "Could not read the size of ${files[0]}."; return 1; }

    local with_audio=1
    for ((i = 0; i < n; i++)); do
        has_audio_stream "${files[$i]}" || with_audio=0
    done
    [ "$with_audio" -eq 0 ] && log_warning "Some inputs have no audio track: the merged video will have none."

    local inputs=() graph="" concat_in=""
    for ((i = 0; i < n; i++)); do
        inputs+=(-i "${files[$i]}")
        graph+="[${i}:v]scale=${w}:${h}:force_original_aspect_ratio=decrease,pad=${w}:${h}:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=${fps},format=yuv420p[v${i}];"
        if [ "$with_audio" -eq 1 ]; then
            graph+="[${i}:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo[a${i}];"
            concat_in+="[v${i}][a${i}]"
        else
            concat_in+="[v${i}]"
        fi
    done

    local maps=(-map "[v]") codecs=($(vt_venc h264 18 fast))
    if [ "$with_audio" -eq 1 ]; then
        graph+="${concat_in}concat=n=${n}:v=1:a=1[v][a]"
        maps+=(-map "[a]")
        codecs+=(-c:a aac -b:a 192k)
    else
        graph+="${concat_in}concat=n=${n}:v=1:a=0[v]"
    fi

    log_info "Re-encoding $n videos to ${w}x${h} @ ${fps} fps..."
    run_ffmpeg "$output_path" "${inputs[@]}" -filter_complex "$graph" "${maps[@]}" "${codecs[@]}"
}

# merge_describe <signature>: "h264 1920x1080 @ 30 fps, aac 48000 Hz" for messages
function merge_describe() {
    local v="${1%%|*}" a="${1#*|}" vc w h r ac sr ch fps
    IFS=, read -r vc w h r <<< "$v"
    IFS=, read -r ac sr ch <<< "$a"
    fps=$(awk -v r="$r" 'BEGIN { split(r, p, "/"); if (p[2] > 0) printf "%.4g", p[1] / p[2]; else printf "%s", r }')
    if [ -n "$vc" ]; then printf '%s %sx%s @ %s fps' "$vc" "$w" "$h" "$fps"; else printf 'no video'; fi
    if [ -n "$ac" ]; then printf ', %s %s Hz' "$ac" "$sr"; else printf ', no audio'; fi
}

# merge_reencode_and_report <output> <count> <files...>
function merge_reencode_and_report() {
    local output_path="$1" count="$2"
    shift 2
    if ! merge_reencode "$output_path" "$@"; then
        log_error "Merge failed."
        vt_fail
        return 1
    fi
    vt_report_ok "$1" "$output_path" "inputs=$count" "reencoded=true"
}

function run_batch_process() {
    local output_path="$1"
    shift
    local raw_inputs=("$@")

    check_dependency "ffmpeg" "required"

    local resolved=()
    resolve_merge_inputs resolved "${raw_inputs[@]}"

    local count=${#resolved[@]}
    [ "$count" -gt 0 ] || die "No valid video files found to merge."

    local r
    for r in "${resolved[@]}"; do
        guard_output "$r" "$output_path"
    done

    # An explicit output that already exists is never replaced silently (same policy as every command)
    vt_confirm_overwrite "$output_path" || return 0

    [ -z "$output_path" ] && output_path="${CONFIG_OUTPUT_DIR:-.}/merged_video_$(date +%Y%m%d_%H%M%S).mp4"

    if [ "$count" -eq 1 ]; then
        log_warning "Only 1 video file found to merge."
        if confirm_action "Copy it directly instead of merging?" "N"; then
            if [ "$DRY_RUN" = "1" ]; then
                log_info "Would copy: ${resolved[0]} -> $output_path"
                return 0
            fi
            cp "${resolved[0]}" "$output_path" || { vt_fail; return 1; }
            vt_report_ok "${resolved[0]}" "$output_path"
            return 0
        fi
        die "Need more than 1 file to merge."
    fi

    if [ "${MERGE_REENCODE:-0}" = "1" ]; then
        merge_reencode_and_report "$output_path" "$count" "${resolved[@]}"
        return $?
    fi

    # The concat list format has no way to write a newline inside a file name
    for r in "${resolved[@]}"; do
        if [[ "$r" == *$'\n'* ]]; then
            log_error "A file name contains a newline, which the concat list cannot express: rename it or use --reencode."
            vt_fail
            return 1
        fi
    done

    # Stream copy only works when every input has the same codec, size and frame rate
    local first_sig sig
    first_sig=$(merge_signature "${resolved[0]}")
    for r in "${resolved[@]:1}"; do
        sig=$(merge_signature "$r")
        if [ "$sig" != "$first_sig" ]; then
            log_warning "These videos cannot be joined as they are:"
            echo "    $(basename "${resolved[0]}")  ->  $(merge_describe "$first_sig")"
            echo "    $(basename "$r")  ->  $(merge_describe "$sig")"
            # A person is here: offer the fix instead of just refusing
            if vt_is_interactive; then
                echo ""
                echo "  Re-encoding converts every clip to the format of the first one (H.264 + AAC)."
                echo "  It takes longer than a plain join, but lets you mix any clips."
                if confirm_action "Re-encode and merge them?" "Y"; then
                    merge_reencode_and_report "$output_path" "$count" "${resolved[@]}"
                    return $?
                fi
                log_warning "Merge cancelled: nothing was written."
                return 1
            fi
            log_error "'$(basename "$r")' differs from '$(basename "${resolved[0]}")' (codec, size, frame rate or audio)."
            log_info "Hint: add --reencode to normalize the inputs and merge them anyway."
            vt_fail
            return 1
        fi
    done

    local list_file file_path
    vt_mktemp; list_file="$REPLY"

    for r in "${resolved[@]}"; do
        file_path="$(absolutize_path "$r")"
        file_path="$(fix_path_for_wsl "$file_path")"
        # The concat format uses single quotes: a ' in the name is escaped as '\''
        echo "file '${file_path//\'/\'\\\'\'}'" >> "$list_file"
    done

    log_info "Merging $count videos..."
    if ! run_ffmpeg "$output_path" -f concat -safe 0 -i "$list_file" -c copy -dn; then
        log_error "Merge failed."
        vt_fail
        return 1
    fi
    vt_report_ok "${resolved[0]}" "$output_path" "inputs=$count"
}

function run_interactive_menu() {
    select_file_or_folder "Select a folder containing videos to merge:"
    if [ $? -ne 0 ]; then return; fi

    run_batch_process "" "$SELECTED_PATH"
}

function module_run() {
    run_interactive_menu
}

function module_run_args() {
    local INPUTS=() OUTPUT=""
    MERGE_REENCODE=0   # never inherit it from the environment

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:o:h-:" opt; do
      case $opt in
        i) INPUTS+=("$OPTARG") ;;
        o) OUTPUT="$OPTARG" ;;
        h) usage; exit 0 ;;
        -) case "$OPTARG" in
               reencode) MERGE_REENCODE=1 ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    if [ ${#INPUTS[@]} -gt 0 ]; then
        run_batch_process "$OUTPUT" "${INPUTS[@]}"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
