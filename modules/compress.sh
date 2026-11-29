#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Module to compress / transcode videos with quality control.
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

MODULE_NAME="Compress Video"
MODULE_DESCRIPTION="Compress video by CRF quality or target file size."
MODULE_COMMAND="compress"

function usage() {
    echo "Usage: video-tools $MODULE_COMMAND [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  -i <input>     Input video file or folder."
    echo "  -q <crf>       Quality (CRF 0-51, lower=better, default: 23)."
    echo "  -o <output>    Output file (single file mode only)."
    echo "  --target-size  Target file size (e.g. 500K, 50M, 1.5G)."
    echo "  --h265         Use H.265/HEVC codec instead of H.264."
    echo "  --no-h265      Force H.264 even if prefer-h265 is set in the config."
    echo "  --preset       Encoding preset (ultrafast, medium, slow, veryslow)."
    echo "  --profile <p>  Ready-made settings: web, whatsapp, discord or archive (explicit flags win)."
    echo "  -h             Show this help message."
    echo ""
    echo "Examples:"
    echo "  video-tools compress -i video.mp4 -q 23 -o compressed.mp4"
    echo "  video-tools compress -i video.mp4 --target-size 50M"
    echo "  video-tools compress -i folder/ -q 28 --h265"
    echo "  video-tools compress -i clip.mp4 --profile whatsapp"
}

function compress_single_file() {
    local input_path="$1" output_path="$2" crf="$3" use_h265="$4" encoder_preset="$5" target_size="$6" max_height="$7"
    local base_name
    base_name=$(basename "$input_path")

    [ -z "$output_path" ] && output_path=$(vt_default_output "$input_path" compressed mp4)

    local family="h264"
    [ "$use_h265" = "1" ] && family="h265"

    local bitrate=""
    if [ -n "$target_size" ]; then
        local duration target_kb
        duration=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$input_path" 2>/dev/null | cut -d. -f1)
        target_kb=$(size_to_kb "$target_size")
        if [[ "$duration" =~ ^[0-9]+$ ]] && [ "$duration" -gt 0 ]; then
            # KB -> kbit/s over the duration, minus the 128k audio track
            bitrate=$((target_kb * 8 / duration - 128))
            [ "$bitrate" -lt 100 ] && bitrate=100
        else
            log_warning "Could not determine duration for target size. Falling back to CRF."
        fi
    fi

    # Software (libx264/libx265) by default; the GPU encoder when --hwaccel resolved one
    local venc codec
    venc=$(vt_venc "$family" "$crf" "${encoder_preset:-medium}" "$bitrate")
    codec=$(echo "$venc" | awk '{ print $2 }')

    local rate_label="CRF $crf"
    [ -n "$bitrate" ] && rate_label="${bitrate}k bitrate"
    log_info "Compressing '$base_name' ($rate_label, encoder: $codec)..."

    # $venc has no spaces inside any value: it is split into arguments on purpose
    local args=(-i "$input_path" $venc -pix_fmt yuv420p -c:a aac -b:a 128k -movflags +faststart)
    [ "$use_h265" = "1" ] && args+=(-tag:v hvc1)   # makes H.265 playable in Apple players
    [ -n "$max_height" ] && args+=(-vf "scale=-2:'min(${max_height},ih)'")

    if ! run_ffmpeg -p "$input_path" "$output_path" "${args[@]}"; then
        log_error "Compression failed for $base_name."
        return 1
    fi
    vt_report_ok "$input_path" "$output_path" "crf=$crf" "codec=$codec"
}

function run_batch_process() {
    local input_path="$1"
    local crf="$2"
    local output_path="$3"
    local use_h265="$4"
    local encoder_preset="$5"
    local target_size="$6"
    local max_height="$7"

    check_dependency "ffmpeg" "required"
    require_uint "CRF (-q)" "$crf" 0 51
    require_choice "Preset (--preset)" "$encoder_preset" ultrafast superfast veryfast faster fast medium slow slower veryslow
    [ -z "$target_size" ] || is_size_value "$target_size" || die "Target size (--target-size) must look like 500K, 50M or 1.5G (got '$target_size')."
    [ -z "$max_height" ] || require_uint "Max height" "$max_height" 16 8640

    vt_run_inputs "$input_path" "$output_path" compress_single_file "$crf" "$use_h265" "$encoder_preset" "$target_size" "$max_height"
}

function run_interactive_menu() {
    select_file_or_folder "Select a video file or folder to compress:"
    if [ $? -ne 0 ]; then return; fi

    # The saved settings (menu > Configuration) are the defaults offered here
    local default_crf="${CONFIG_DEFAULT_CRF:-23}" crf
    read -p "Enter CRF quality (0-51, Enter = $default_crf): " crf
    crf=${crf:-$default_crf}
    if ! [[ "$crf" =~ ^[0-9]+$ ]] || [ "$crf" -lt 0 ] || [ "$crf" -gt 51 ]; then
        log_error "CRF must be between 0 and 51."
        return
    fi

    local use_h265="" default_h265="n" hint="y/N"
    case "${CONFIG_PREFER_H265:-}" in yes|1|true) default_h265="y"; hint="Y/n" ;; esac
    read -p "Use H.265/HEVC? ($hint): " use_h265
    use_h265=${use_h265:-$default_h265}

    run_batch_process "$SELECTED_PATH" "$crf" "" "$([[ "$use_h265" =~ ^[Yy] ]] && echo 1 || echo 0)" "medium" ""
}

function module_run() {
    run_interactive_menu
}

# apply_profile <name>: sets P_CRF, P_H265, P_PRESET, P_TARGET, P_MAXH for a ready-made profile
function apply_profile() {
    P_CRF="" P_H265="" P_PRESET="" P_TARGET="" P_MAXH=""
    case "$1" in
        web)      P_CRF=26; P_H265=0; P_PRESET=medium; P_MAXH=720 ;;
        whatsapp) P_CRF=28; P_H265=0; P_PRESET=medium; P_TARGET=15M; P_MAXH=720 ;;
        discord)  P_CRF=28; P_H265=0; P_PRESET=medium; P_TARGET=9M; P_MAXH=720 ;;
        archive)  P_CRF=22; P_H265=1; P_PRESET=slow ;;
        *) die "Unknown profile '$1' (use web, whatsapp, discord or archive)." ;;
    esac
}

function module_run_args() {
    # Defaults come from `video-tools config` (crf, prefer-h265) when set
    local INPUT="" OUTPUT="" CRF="${CONFIG_DEFAULT_CRF:-23}" USE_H265="0" PRESET="medium" TARGET_SIZE="" PROFILE="" MAX_HEIGHT=""
    local CRF_SET=0 H265_SET=0 PRESET_SET=0 TARGET_SET=0
    case "${CONFIG_PREFER_H265:-}" in yes|1|true) USE_H265="1" ;; esac

    for arg in "$@"; do
        [ "$arg" = "--help" ] && { usage; exit 0; }
    done

    OPTIND=1
    while getopts ":i:q:o:h-:" opt; do
      case $opt in
        i) INPUT="$OPTARG" ;;
        q) CRF="$OPTARG"; CRF_SET=1 ;;
        o) OUTPUT="$OPTARG" ;;
        h) usage; exit 0 ;;
        -) case "$OPTARG" in
               target-size) TARGET_SIZE="${!OPTIND}"; TARGET_SET=1; OPTIND=$((OPTIND+1)) ;;
               profile) PROFILE="${!OPTIND}"; OPTIND=$((OPTIND+1)) ;;
               h265) USE_H265="1"; H265_SET=1 ;;
               no-h265) USE_H265="0"; H265_SET=1 ;;
               preset) PRESET="${!OPTIND}"; PRESET_SET=1; OPTIND=$((OPTIND+1)) ;;
               *) echo "Invalid option: --$OPTARG" >&2; usage; exit 1 ;;
           esac ;;
        :) echo "Option -$OPTARG requires an argument." >&2; usage; exit 1 ;;
        \?) echo "Invalid option: -$OPTARG" >&2; usage; exit 1 ;;
      esac
    done

    [ -z "$CRF" ] && CRF="${CONFIG_DEFAULT_CRF:-23}"
    [ -z "$PRESET" ] && PRESET="medium"

    if [ -n "$PROFILE" ]; then
        apply_profile "$PROFILE"
        [ "$CRF_SET" -eq 0 ] && CRF="$P_CRF"
        [ "$H265_SET" -eq 0 ] && USE_H265="$P_H265"
        [ "$PRESET_SET" -eq 0 ] && PRESET="$P_PRESET"
        [ "$TARGET_SET" -eq 0 ] && TARGET_SIZE="$P_TARGET"
        MAX_HEIGHT="$P_MAXH"
    fi

    if [ -n "$INPUT" ]; then
        run_batch_process "$INPUT" "$CRF" "$OUTPUT" "$USE_H265" "$PRESET" "$TARGET_SIZE" "$MAX_HEIGHT"
        vt_status
    else
        vt_no_input_fallback
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    module_run_args "$@"
fi
