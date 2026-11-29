#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0 — Shared module helpers
# Copyright (C) 2025 CeleroLab
#
# Description: Everything modules have in common: library loading, input
# discovery (file or folder, optionally in parallel), output naming, the single
# ffmpeg entry point (dry-run, progress, atomic output, history, readable errors)
# and temp-file cleanup.
#
# A module only provides a "<name>_single_file" function with the signature
#   <name>_single_file <input> <output-or-empty> [module options...]
# and calls: vt_run_inputs <input-path> <output> <name>_single_file [options...]
# ==============================================================================

[[ -n "$VT_COMMON_LOADED" ]] && return 0
VT_COMMON_LOADED=1

# Bumped when modules start to need something the libraries did not have. Modules check it so a session
# that was open during an upgrade (old libraries in memory, new modules read from disk) stops with a
# clear message instead of "command not found".
VT_LIB_API=1

VT_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Load the base libraries unless the entry point already did
if [[ -z "$ENVIRONMENT" ]]; then
    source "$VT_LIB_DIR/core.sh"
    source "$VT_LIB_DIR/utils.sh"
    detect_environment
fi
source "$VT_LIB_DIR/progress.sh"
source "$VT_LIB_DIR/parallel.sh"

DRY_RUN="${DRY_RUN:-0}"
JSON_MODE="${JSON_MODE:-0}"
PIPE_MODE="${PIPE_MODE:-0}"

# Extensions processed when a folder is given (matched case-insensitively)
VT_EXTENSIONS=(mp4 mov avi mkv webm m4v)

# -- Temp files and cleanup ----------------------------------------------------

VT_TMP_PATHS=()

function vt_cleanup() {
    local p
    for p in "${VT_TMP_PATHS[@]}"; do
        [ -n "$p" ] && rm -rf "$p" 2>/dev/null
    done
    VT_TMP_PATHS=()
}

# Idempotent: safe to call again in subshells, which do not inherit traps.
function vt_install_traps() {
    trap vt_cleanup EXIT
    trap 'vt_cleanup; exit 130' INT
    trap 'vt_cleanup; exit 143' TERM
}

function vt_register_tmp() {
    VT_TMP_PATHS+=("$1")
    vt_install_traps
}

function vt_unregister_tmp() {
    local i
    for i in "${!VT_TMP_PATHS[@]}"; do
        [ "${VT_TMP_PATHS[$i]}" = "$1" ] && unset 'VT_TMP_PATHS[i]'
    done
}

# vt_mktemp [mktemp args]: result in $REPLY (not stdout, so the registration
# survives: a $(...) call would register the path in a subshell and lose it).
function vt_mktemp() {
    REPLY="$(mktemp "$@")" || die "Failed to create a temporary file or directory."
    vt_register_tmp "$REPLY"
}

# -- Input discovery -----------------------------------------------------------

# vt_collect_files <result-array-name> <dir>: sorted media files directly inside dir.
function vt_collect_files() {
    local -n _vt_out=$1
    local dir="$2" ext f
    local find_args=() depth=(-maxdepth 1)
    [ "${VT_RECURSIVE:-0}" = "1" ] && depth=()
    for ext in "${VT_EXTENSIONS[@]}"; do
        find_args+=(-o -iname "*.$ext")
    done
    unset 'find_args[0]'
    find_args=("${find_args[@]}")
    _vt_out=()
    while IFS= read -r -d '' f; do
        _vt_out+=("$f")
    done < <(find "$dir" "${depth[@]}" -type f \( "${find_args[@]}" \) ! -name '*.vt-part.*' -print0 2>/dev/null | sort -z)
}

# vt_confirm_overwrite <explicit-output>: an explicit output that already exists is never
# replaced silently. Returns 0 to go ahead (no output given, it does not exist, dry run,
# --force, or the user said yes) and 1 when the user declined. Without a terminal it dies
# and asks for --force. Every command that writes a user-chosen file goes through here.
function vt_confirm_overwrite() {
    local out="$1"
    { [ -n "$out" ] && [ -e "$out" ] && [ "$DRY_RUN" != "1" ] && [ "${VT_FORCE:-0}" != "1" ]; } || return 0
    if vt_is_interactive; then
        confirm_action "Output already exists: $out. Overwrite?" "N" || { log_warning "Skipped: $out was not overwritten."; return 1; }
        return 0
    fi
    die "Output already exists: $out (use --force to overwrite)."
}

# vt_run_inputs <input-path> <output> <fn> [fn args...]
# Calls: fn <file> <output> [fn args...] once for a file, or once per media file
# in a folder (output is ignored there). Runs in parallel with --parallel N.
# Returns 1 (and records a failure) if any file failed.
function vt_run_inputs() {
    local input_path="$1" output_path="$2" fn="$3"
    shift 3

    input_path=$(fix_path_for_wsl "$input_path")
    [ -e "$input_path" ] || die "Input '$input_path' does not exist."

    if [ -f "$input_path" ]; then
        guard_output "$input_path" "$output_path"
        vt_confirm_overwrite "$output_path" || return 0
        if ! "$fn" "$input_path" "$output_path" "$@"; then
            vt_fail
            return 1
        fi
        return 0
    fi

    [ -d "$input_path" ] || die "Invalid input type: $input_path"

    [ -n "$output_path" ] && log_warning "Output argument ignored in folder mode: files are saved next to the originals."

    local files=()
    vt_collect_files files "$input_path"
    if [ ${#files[@]} -eq 0 ]; then
        log_warning "No video files found in: $input_path"
        return 0
    fi

    local failed=0 f r
    if [ "${PARALLEL_JOBS:-0}" -gt 1 ] 2>/dev/null && [ ${#files[@]} -gt 1 ]; then
        local jobs=() results=()
        for f in "${files[@]}"; do
            jobs+=("$(parallel_job "$fn" "$f" "" "$@")")
        done
        vt_hw_prime
        VT_PARALLEL_ACTIVE=1   # no per-file progress bars: they would overwrite each other
        run_parallel results "${jobs[@]}" || true
        VT_PARALLEL_ACTIVE=0
        for r in "${results[@]}"; do
            [ "$r" -ne 0 ] && ((failed++))
        done
    else
        for f in "${files[@]}"; do
            "$fn" "$f" "" "$@" || ((failed++))
        done
    fi

    if [ "$failed" -gt 0 ]; then
        log_error "$failed of ${#files[@]} file(s) failed."
        vt_fail
        return 1
    fi
    return 0
}

# -- Output naming -------------------------------------------------------------

# vt_default_output <input> <suffix> <ext>: <dir>/<name>_<suffix>_<timestamp>.<ext>
# where <dir> is the configured output-dir or the input's own directory.
# The name never collides with an existing file or with another input: files with the same
# name from different folders (recursive runs into one --out-dir) get a numeric suffix, and
# parallel workers, which cannot see each other's pending outputs, get a short hash of the
# input path.
function vt_default_output() {
    local input="$1" suffix="$2" ext="$3"
    local dir base stem candidate n=1 tag=""
    dir="${CONFIG_OUTPUT_DIR:-$(dirname "$input")}"
    [ "$DRY_RUN" = "1" ] || mkdir -p "$dir" 2>/dev/null
    base="$(basename "$input")"
    if [ "${VT_PARALLEL_ACTIVE:-0}" = "1" ]; then
        tag="_$(printf '%08x' "$(printf '%s' "$input" | cksum | cut -d' ' -f1)")"
    fi
    stem="${dir%/}/${base%.*}_${suffix}_$(date +%Y%m%d_%H%M%S)${tag}"
    candidate="${stem}.${ext}"
    while [ -e "$candidate" ] || [ -e "${candidate%.*}.vt-part.${candidate##*.}" ]; do
        n=$((n + 1))
        candidate="${stem}_${n}.${ext}"
    done
    printf '%s' "$candidate"
}

# -- ffmpeg entry point --------------------------------------------------------

# run_ffmpeg [-p <progress-input>] <output|""> <ffmpeg args (without output)...>
#
# * <output> is written to "<name>.vt-part.<ext>" and renamed on success, so an
#   interrupted run never leaves a truncated file at the final path.
# * An empty <output> means the args already contain their own outputs (segment
#   patterns, null muxer...): no temp file, no rename.
# * --dry-run prints the command instead of running it.
# * On failure the last ffmpeg error lines are shown.
function run_ffmpeg() {
    local progress_input=""
    if [ "$1" = "-p" ]; then
        progress_input="$2"
        shift 2
    fi
    local output="$1"
    shift

    local target="" cmd=(ffmpeg -nostdin -hide_banner)
    cmd+=("$@")
    if [ -n "$output" ]; then
        target="${output%.*}.vt-part.${output##*.}"
        cmd+=("$target")
    fi

    if [ "$DRY_RUN" = "1" ]; then
        local shown
        shown="$(printf ' %q' "${cmd[@]}")"
        log_info "Dry run:${shown}"
        return 0
    fi

    local errlog status t0=$SECONDS
    vt_mktemp; errlog="$REPLY"
    [ -n "$target" ] && vt_register_tmp "$target"

    if [ -n "$progress_input" ] && [ "${VT_PARALLEL_ACTIVE:-0}" != "1" ] && [ "$JSON_MODE" != "1" ] && [ "$PIPE_MODE" != "1" ] && { [ -t 1 ] || [ "${VIDEO_TOOLS_PROGRESS:-0}" = "1" ]; }; then
        run_with_progress "$progress_input" "${cmd[@]:1}" 2>"$errlog"
        status=$?
    else
        "${cmd[@]}" -v error -y 2>"$errlog"
        status=$?
    fi

    if [ "$status" -eq 0 ] && [ -n "$target" ]; then
        mv -f "$target" "$output" || status=1
    fi

    if [ "$status" -ne 0 ]; then
        [ -n "$target" ] && rm -f "$target"
        local line
        while IFS= read -r line; do
            [ -n "$line" ] && log_error "ffmpeg: $line"
        done < <(tail -n 5 "$errlog")
        vt_error_hint "$errlog"
    fi

    VT_ELAPSED=$(( ${VT_ELAPSED:-0} + SECONDS - t0 ))

    [ -n "$target" ] && vt_unregister_tmp "$target"
    rm -f "$errlog"
    vt_unregister_tmp "$errlog"
    return "$status"
}

# vt_error_hint <ffmpeg-stderr-file>: print one actionable suggestion for common failures.
function vt_error_hint() {
    local log="$1" hint=""
    if grep -qi "Unknown encoder" "$log"; then
        hint="This ffmpeg build lacks that encoder. Run 'video-tools doctor' for install instructions."
    elif grep -qi "No such filter" "$log"; then
        hint="A required ffmpeg filter is missing (stabilize needs libvidstab). Run 'video-tools doctor'."
    elif grep -qi "moov atom not found\|Invalid data found when processing input" "$log"; then
        hint="The input does not look like a valid or complete media file."
    elif grep -qi "Permission denied" "$log"; then
        hint="Check the permissions of the input file and of the output folder."
    elif grep -qi "No space left" "$log"; then
        hint="The disk is full: free some space or change the output folder (video-tools config set output-dir ...)."
    elif grep -qi "does not contain any stream" "$log"; then
        hint="Nothing to write: the input probably lacks the stream this operation needs (for example, no audio track)."
    elif grep -qi "not currently supported in container\|Could not find tag for codec" "$log"; then
        hint="That codec cannot be stored in this container: use another output extension or re-encode."
    elif [ "$MODULE_COMMAND" = "merge" ]; then
        hint="Merge copies streams, so all inputs must share codec, resolution, frame rate and audio layout; use --reencode to merge different videos."
    fi
    [ -n "$hint" ] && log_info "Hint: $hint"
    return 0
}

# vt_file_size <path>: size in bytes (0 if missing)
function vt_file_size() {
    local s
    s=$(wc -c < "$1" 2>/dev/null | tr -d ' ')
    echo "${s:-0}"
}

# human_size <bytes>: "812 B", "3.4 MB"...
function human_size() {
    awk -v b="$1" 'BEGIN {
        split("B KB MB GB TB", u, " ")
        i = 1
        while (b >= 1024 && i < 5) { b /= 1024; i++ }
        if (i == 1) printf "%d %s", b, u[i]; else printf "%.1f %s", b, u[i]
    }'
}

# vt_report_ok <input> <output> [key=value ...]: success summary, JSON, pipe.
# The summary shows output size, change versus the input and the time spent.
function vt_report_ok() {
    local input="$1" output="$2"
    shift 2
    if [ "$DRY_RUN" = "1" ]; then
        log_info "Would create: $output"
        return 0
    fi

    local size_in size_out summary secs="${VT_ELAPSED:-0}"
    VT_ELAPSED=0
    size_in=$(vt_file_size "$input")
    size_out=$(vt_file_size "$output")
    summary="$(human_size "$size_out")"
    # Comparing sizes only makes sense when the output replaces the input
    case "$MODULE_COMMAND:${output##*.}" in
        merge:*|*:jpg|*:jpeg|*:png|*:bmp|*:webp|*:wav) ;;
        *)
            if [ "$size_in" -gt 0 ]; then
                summary+=", $(awk -v i="$size_in" -v o="$size_out" 'BEGIN { printf "%+.0f%%", (o - i) * 100 / i }') vs $(human_size "$size_in")"
            fi ;;
    esac
    [ "$secs" -gt 0 ] && summary+=", ${secs}s"

    log_success "Created: $output ($summary)"
    [ "$JSON_MODE" -eq 1 ] && json_result "ok" "module=$MODULE_COMMAND" "input=$input" "output=$output" "size_in=$size_in" "size_out=$size_out" "seconds=$secs" "$@"
    [ "$PIPE_MODE" -eq 1 ] && echo "$output"
    return 0
}

# vt_no_input_fallback: shared tail of module_run_args when no -i was given.
function vt_no_input_fallback() {
    if check_tty; then
        run_interactive_menu
    else
        echo "Error: Non-interactive session detected and no arguments provided." >&2
        usage
        exit 1
    fi
}

# -- Hardware video encoding -----------------------------------------------------
#
# Opt-in (--hwaccel, config "hwaccel"). Only the ENCODER moves to the GPU: filters and decoding
# stay on the CPU, and "copy" operations never re-encode. Supported: nvenc (NVIDIA),
# videotoolbox (macOS) and qsv (Intel). A listed encoder is not proof the hardware is there,
# so every kind is probed with a real 0.2 s encode before it is used.

VT_HW_KINDS="nvenc videotoolbox qsv"

# vt_hw_probe <kind>: success only if that H.264 hardware encoder really works on this machine
function vt_hw_probe() {
    local enc
    case "$1" in
        nvenc|videotoolbox|qsv) enc="h264_$1" ;;
        *) return 1 ;;
    esac
    # Capture first: "grep -q" closing the pipe early would make ffmpeg fail under pipefail
    local listed
    listed=$(ffmpeg -hide_banner -encoders 2>/dev/null)
    [[ "$listed" == *" $enc "* ]] || return 1
    ffmpeg -nostdin -v error -f lavfi -i nullsrc=s=256x256:d=0.2 -c:v "$enc" -f null - >/dev/null 2>&1
}

# (A second argument silences the messages: the interactive menu reports the result itself.)
# vt_resolve_hwaccel <off|auto|nvenc|videotoolbox|qsv>: decide once, in the entry point, and
# export VT_HW_KIND (empty = software). Exported so parallel workers and re-invocations agree
# without probing again.
function vt_resolve_hwaccel() {
    local mode="${1:-off}" quiet="${2:-}" kind order
    VT_HW_KIND=""
    case "$mode" in
        off|"") ;;
        auto)
            if [ "$(uname -s)" = "Darwin" ]; then order="videotoolbox"; else order="nvenc qsv"; fi
            for kind in $order; do
                if vt_hw_probe "$kind"; then VT_HW_KIND="$kind"; break; fi
            done
            if [ -z "$VT_HW_KIND" ] && [ -z "$quiet" ]; then
                log_info "No usable hardware encoder found: encoding on the CPU (libx264/libx265)."
            fi
            ;;
        nvenc|videotoolbox|qsv)
            vt_hw_probe "$mode" || die "Hardware encoder '$mode' is not usable on this machine (run: video-tools doctor)."
            VT_HW_KIND="$mode"
            ;;
        *) die "Unknown --hwaccel value '$mode' (use off, auto, nvenc, videotoolbox or qsv)." ;;
    esac
    export VT_HW_KIND
    [ -n "$VT_HW_KIND" ] && [ -z "$quiet" ] && log_info "Hardware encoding: $VT_HW_KIND"
    return 0
}

# vt_auto_hw_kind [quiet]: the kind "auto" resolves to ("" = CPU). Decided lazily, the first time an
# encoder is really needed, so commands that never re-encode (info, trim by copy, split...) do not pay
# for the probe. The answer is kept in the file $VT_HW_CACHE, which every subshell and parallel worker
# can read, so the machine is probed once per run. It prints a note on stderr (stdout carries the
# value): the GPU in use, or - only when auto was asked for explicitly - that the CPU is used instead.
function vt_auto_hw_kind() {
    local quiet="${1:-}" cache="${VT_HW_CACHE:-}" kind="" k order
    if [ -n "$cache" ] && [ -s "$cache" ]; then
        kind="$(cat "$cache")"
        [ "$kind" = "none" ] && kind=""
        printf '%s' "$kind"
        return 0
    fi
    if [ "$(uname -s)" = "Darwin" ]; then order="videotoolbox"; else order="nvenc qsv"; fi
    for k in $order; do
        if vt_hw_probe "$k"; then kind="$k"; break; fi
    done
    [ -n "$cache" ] && echo "${kind:-none}" > "$cache" 2>/dev/null
    if [ -z "$quiet" ]; then
        if [ -n "$kind" ]; then
            log_info "Hardware encoding: $kind" >&2
        elif [ "${VT_HWACCEL_EXPLICIT:-0}" = "1" ]; then
            log_info "No usable hardware encoder found: encoding on the CPU (libx264/libx265)." >&2
        fi
    fi
    printf '%s' "$kind"
}

# vt_hw_prime: decide "auto" now, in the parent, before parallel workers start, so they do not all
# probe (and announce) at the same moment.
function vt_hw_prime() {
    [ -n "${VT_HW_KIND+x}" ] && return 0
    [ "${VT_HW_AUTO:-0}" = "1" ] || return 0
    vt_auto_hw_kind > /dev/null
}

# vt_venc <h264|h265> <crf> <preset> [bitrate-kbps]
# Prints the video encoder arguments (no spaces inside any value, so callers expand it unquoted):
#   software:  -c:v libx264 -crf 23 -preset medium         (or -b:v 800k instead of -crf)
#   hardware:  the equivalent for the resolved kind, quality mapped from the CRF (nvenc: cq = crf + 2,
#              calibrated by measurement; videotoolbox and qsv mappings are untested estimates)
# Quality is a best-effort equivalent, not identical: GPU encoders trade some efficiency for speed.
function vt_venc() {
    local codec="$1" crf="${2:-23}" preset="${3:-medium}" bitrate="$4"
    local sw="libx264" hw="h264" p q kind=""
    [ "$codec" = "h265" ] && { sw="libx265"; hw="hevc"; }

    # VT_HW_KIND set (even to "") means the decision was made; otherwise "auto" is resolved on demand
    if [ -n "${VT_HW_KIND+x}" ]; then
        kind="$VT_HW_KIND"
    elif [ "${VT_HW_AUTO:-0}" = "1" ]; then
        kind="$(vt_auto_hw_kind)"
    fi

    case "$kind" in
        nvenc)
            case "$preset" in
                ultrafast|superfast) p=p1 ;; veryfast) p=p2 ;; faster) p=p3 ;; fast) p=p4 ;;
                medium) p=p5 ;; slow) p=p6 ;; *) p=p7 ;;
            esac
            if [ -n "$bitrate" ]; then
                echo "-c:v ${hw}_nvenc -preset $p -rc vbr -b:v ${bitrate}k"
            else
                # Measured on a 4K-noise and a 1080p test source (SSIM vs original): NVENC -cq N+2 gives
                # about the same quality and size as x264/x265 -crf N (cq == crf made files ~1.3x larger).
                q=$((crf + 2)); [ "$q" -gt 51 ] && q=51
                echo "-c:v ${hw}_nvenc -preset $p -rc vbr -cq $q -b:v 0"
            fi ;;
        videotoolbox)
            if [ -n "$bitrate" ]; then
                echo "-c:v ${hw}_videotoolbox -b:v ${bitrate}k"
            else
                q=$((100 - crf * 2)); [ "$q" -lt 1 ] && q=1; [ "$q" -gt 100 ] && q=100
                echo "-c:v ${hw}_videotoolbox -q:v $q"
            fi ;;
        qsv)
            case "$preset" in
                ultrafast|superfast|veryfast) p=veryfast ;; faster) p=faster ;; fast) p=fast ;;
                medium) p=medium ;; slow) p=slow ;; slower) p=slower ;; *) p=veryslow ;;
            esac
            if [ -n "$bitrate" ]; then
                echo "-c:v ${hw}_qsv -preset $p -b:v ${bitrate}k"
            else
                echo "-c:v ${hw}_qsv -preset $p -global_quality $crf"
            fi ;;
        *)
            if [ -n "$bitrate" ]; then
                echo "-c:v $sw -b:v ${bitrate}k -preset $preset"
            else
                echo "-c:v $sw -crf $crf -preset $preset"
            fi ;;
    esac
}
