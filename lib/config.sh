#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0 — Configuration Library
# Copyright (C) 2025 CeleroLab
#
# Description: Persistent user configuration via ~/.config/video-tools/config.
#
# The config file is parsed line by line (KEY="value"); it is never sourced, so
# a tampered file cannot execute code. Values are validated on load and save.
# Precedence: environment variable > config file > built-in default.
# ==============================================================================

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/video-tools"
CONFIG_FILE="$CONFIG_DIR/config"
PRESETS_DIR="$CONFIG_DIR/presets"
HISTORY_FILE="$CONFIG_DIR/history"

# Default values
CONFIG_OUTPUT_DIR=""
CONFIG_PARALLEL_JOBS=""
CONFIG_DEFAULT_CRF=""
CONFIG_PREFER_H265=""
CONFIG_HWACCEL=""
CONFIG_PREVIEW_ENABLED=""

# What the config FILE holds (file key -> value). The CONFIG_* variables above are the effective values
# (environment first); saving writes only this table, so an environment override is never persisted.
declare -A CONFIG_PERSISTED=()

function ensure_config_dir() {
    mkdir -p "$CONFIG_DIR" "$PRESETS_DIR" 2>/dev/null
}

# config_validate <key> <value>: returns 0 when the value is acceptable.
# An empty value is always valid (it means "unset").
function config_validate() {
    local key="$1" value="$2"
    [ -z "$value" ] && return 0
    case "$key" in
        output-dir)
            [[ "$value" != *[[:cntrl:]]* ]] ;;
        parallel)
            [[ "$value" =~ ^[0-9]+$ ]] && [ "$value" -le 256 ] ;;
        crf)
            [[ "$value" =~ ^[0-9]+$ ]] && [ "$value" -le 51 ] ;;
        prefer-h265)
            [[ "$value" =~ ^(yes|no|0|1|true|false)$ ]] ;;
        hwaccel)
            [[ "$value" =~ ^(off|auto|nvenc|videotoolbox|qsv)$ ]] ;;
        *)  return 1 ;;
    esac
}

function load_config() {
    ensure_config_dir

    CONFIG_PERSISTED=()
    local -A file_vals=()
    if [ -r "$CONFIG_FILE" ]; then
        local line
        while IFS= read -r line || [ -n "$line" ]; do
            if [[ "$line" =~ ^VIDEO_TOOLS_(OUTPUT_DIR|PARALLEL|CRF|H265|HWACCEL)=\"(.*)\"$ ]]; then
                file_vals["${BASH_REMATCH[1]}"]="${BASH_REMATCH[2]}"
            fi
        done < "$CONFIG_FILE"
    fi

    local fk
    for fk in "${!file_vals[@]}"; do CONFIG_PERSISTED["$fk"]="${file_vals[$fk]}"; done

    CONFIG_OUTPUT_DIR="${VIDEO_TOOLS_OUTPUT_DIR:-${file_vals[OUTPUT_DIR]:-}}"
    CONFIG_PARALLEL_JOBS="${VIDEO_TOOLS_PARALLEL:-${file_vals[PARALLEL]:-}}"
    CONFIG_DEFAULT_CRF="${VIDEO_TOOLS_CRF:-${file_vals[CRF]:-}}"
    CONFIG_PREFER_H265="${VIDEO_TOOLS_H265:-${file_vals[H265]:-}}"
    CONFIG_HWACCEL="${VIDEO_TOOLS_HWACCEL:-${file_vals[HWACCEL]:-}}"

    # Drop (and report) anything that does not validate
    local pair key var
    for pair in "output-dir:CONFIG_OUTPUT_DIR" "parallel:CONFIG_PARALLEL_JOBS" "crf:CONFIG_DEFAULT_CRF" "prefer-h265:CONFIG_PREFER_H265" "hwaccel:CONFIG_HWACCEL"; do
        key="${pair%%:*}"
        var="${pair#*:}"
        if ! config_validate "$key" "${!var}"; then
            log_warning "Ignoring invalid config value for '$key'."
            printf -v "$var" '%s' ""
            fk="$(_config_filekey "$key")"
            unset "CONFIG_PERSISTED[$fk]"
        fi
    done
}

# _config_filekey <key>: the name used in the config file for a CLI key
function _config_filekey() {
    case "$1" in
        output-dir)  echo OUTPUT_DIR ;;
        parallel)    echo PARALLEL ;;
        crf)         echo CRF ;;
        prefer-h265) echo H265 ;;
        hwaccel)     echo HWACCEL ;;
    esac
}

# config_env_override <key>: print the environment variable that overrides this setting, if any
function config_env_override() {
    local name="VIDEO_TOOLS_$(_config_filekey "$1")"
    [ -n "${!name:-}" ] && echo "$name"
    return 0
}

function save_config() {
    ensure_config_dir
    local umask_old
    umask_old="$(umask)"
    umask 077
    cat > "$CONFIG_FILE" <<-CONFEOF
# Video Tools configuration
# Generated on $(date 2>/dev/null || echo "unknown")

VIDEO_TOOLS_OUTPUT_DIR="${CONFIG_PERSISTED[OUTPUT_DIR]:-}"
VIDEO_TOOLS_PARALLEL="${CONFIG_PERSISTED[PARALLEL]:-}"
VIDEO_TOOLS_CRF="${CONFIG_PERSISTED[CRF]:-}"
VIDEO_TOOLS_H265="${CONFIG_PERSISTED[H265]:-}"
VIDEO_TOOLS_HWACCEL="${CONFIG_PERSISTED[HWACCEL]:-}"
CONFEOF
    umask "$umask_old"
    log_success "Configuration saved: $CONFIG_FILE"
}

function config_set() {
    local key="$1"
    local value="$2"
    case "$key" in
        output-dir|parallel|crf|prefer-h265|hwaccel) ;;
        *)
            log_error "Unknown config key: $key (valid: output-dir, parallel, crf, prefer-h265, hwaccel)"
            return 1 ;;
    esac
    if ! config_validate "$key" "$value"; then
        log_error "Invalid value for '$key': $value"
        return 1
    fi
    case "$key" in
        output-dir)  CONFIG_OUTPUT_DIR="$value" ;;
        parallel)    CONFIG_PARALLEL_JOBS="$value" ;;
        crf)         CONFIG_DEFAULT_CRF="$value" ;;
        prefer-h265) CONFIG_PREFER_H265="$value" ;;
        hwaccel)     CONFIG_HWACCEL="$value" ;;
    esac
    CONFIG_PERSISTED["$(_config_filekey "$key")"]="$value"
}

# config_reset: back to the built-in defaults (the file is rewritten empty; an environment variable
# still overrides on the next start)
function config_reset() {
    CONFIG_PERSISTED=()
    CONFIG_OUTPUT_DIR=""; CONFIG_PARALLEL_JOBS=""; CONFIG_DEFAULT_CRF=""; CONFIG_PREFER_H265=""; CONFIG_HWACCEL=""
    save_config
}

function config_get() {
    local key="$1"
    case "$key" in
        output-dir)  echo "${CONFIG_OUTPUT_DIR:-}" ;;
        parallel)    echo "${CONFIG_PARALLEL_JOBS:-}" ;;
        crf)         echo "${CONFIG_DEFAULT_CRF:-}" ;;
        prefer-h265) echo "${CONFIG_PREFER_H265:-}" ;;
        hwaccel)     echo "${CONFIG_HWACCEL:-}" ;;
        *)           echo "" ;;
    esac
}

function config_show() {
    echo "  $(printf '%-18s' "output-dir:") ${CONFIG_OUTPUT_DIR:-"(current dir)"}"
    echo "  $(printf '%-18s' "parallel:") ${CONFIG_PARALLEL_JOBS:-"(auto)"}"
    echo "  $(printf '%-18s' "crf:") ${CONFIG_DEFAULT_CRF:-"(23)"}"
    echo "  $(printf '%-18s' "prefer-h265:") ${CONFIG_PREFER_H265:-"no"}"
    echo "  $(printf '%-18s' "hwaccel:") ${CONFIG_HWACCEL:-"auto"}"
}

# Preset names become file names: restrict them so "../x" cannot escape PRESETS_DIR.
function preset_name_valid() {
    [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]
}

function preset_save() {
    local name="$1"
    shift
    if ! preset_name_valid "$name"; then
        log_error "Invalid preset name '$name' (use letters, digits, '.', '_' and '-')."
        return 1
    fi
    local arg
    for arg in "$@"; do
        if [[ "$arg" == *$'\n'* ]]; then
            log_error "Preset arguments cannot contain newlines."
            return 1
        fi
    done
    ensure_config_dir
    local file="$PRESETS_DIR/$name.conf"
    echo "# Preset: $name" > "$file"
    echo "# Saved on $(date 2>/dev/null || echo "unknown")" >> "$file"
    for arg in "$@"; do
        # printf, not echo: echo would swallow arguments such as -e or -n
        printf '%s\n' "$arg" >> "$file"
    done
    log_success "Preset '$name' saved ($(wc -l < "$file") args)"
}

function preset_load() {
    local name="$1"
    preset_name_valid "$name" || { log_error "Invalid preset name '$name'."; return 1; }
    local file="$PRESETS_DIR/$name.conf"
    if [ ! -f "$file" ]; then
        log_error "Preset '$name' not found (ls ~/.config/video-tools/presets/)"
        return 1
    fi
    grep -v '^#' "$file" | grep -v '^$'
    return 0
}

function preset_list() {
    ensure_config_dir
    local files=("$PRESETS_DIR"/*.conf)
    if [ ! -e "${files[0]}" ]; then
        log_info "No presets found."
        return
    fi
    echo ""
    for f in "${files[@]}"; do
        local name
        name=$(basename "$f" .conf)
        local count
        count=$(grep -cve '^#\|^$' "$f" 2>/dev/null || echo 0)
        printf "  %-20s %d args\n" "$name" "$count"
    done
}

function preset_delete() {
    local name="$1"
    preset_name_valid "$name" || { log_error "Invalid preset name '$name'."; return 1; }
    local file="$PRESETS_DIR/$name.conf"
    if [ -f "$file" ]; then
        rm "$file"
        log_success "Preset '$name' deleted."
    else
        log_error "Preset '$name' not found."
    fi
}

# History entries are "<date><US><arg1><US><arg2>..." so a run can be replayed
# exactly (history --rerun N) without re-parsing a shell string.
HISTORY_SEP=$'\x1f'

function history_add() {
    ensure_config_dir
    local line a
    line="$(date '+%Y-%m-%d %H:%M:%S')"
    for a in "$@"; do
        [[ "$a" == *$'\n'* ]] && return 0
        line+="${HISTORY_SEP}${a}"
    done
    echo "$line" >> "$HISTORY_FILE"
    local lines
    lines=$(wc -l < "$HISTORY_FILE" 2>/dev/null || echo 0)
    if [ "$lines" -gt 100 ]; then
        tail -n 100 "$HISTORY_FILE" > "$HISTORY_FILE.tmp" && mv "$HISTORY_FILE.tmp" "$HISTORY_FILE"
    fi
}

function history_show() {
    if [ ! -s "$HISTORY_FILE" ]; then
        log_info "No history yet."
        return
    fi
    echo ""
    local total start n line
    total=$(wc -l < "$HISTORY_FILE")
    start=$((total > 20 ? total - 19 : 1))
    local -a parts
    for ((n = start; n <= total; n++)); do
        line=$(sed -n "${n}p" "$HISTORY_FILE")
        if [[ "$line" == *"$HISTORY_SEP"* ]]; then
            IFS="$HISTORY_SEP" read -r -a parts <<< "$line"
            printf '  %3d  %s  %s\n' "$n" "${parts[0]}" "${parts[*]:1}"
        else
            printf '  %3d  %s\n' "$n" "$line"
        fi
    done
    echo ""
    echo "  Re-run an entry with: video-tools history --rerun <number>"
}

# history_args <n>: print the stored arguments of entry n, one per line
function history_args() {
    local n="$1" line
    [[ "$n" =~ ^[0-9]+$ ]] || return 1
    line=$(sed -n "${n}p" "$HISTORY_FILE" 2>/dev/null)
    [[ "$line" == *"$HISTORY_SEP"* ]] || return 1
    local -a parts
    IFS="$HISTORY_SEP" read -r -a parts <<< "$line"
    printf '%s\n' "${parts[@]:1}"
}

function history_clear() {
    : > "$HISTORY_FILE"
    log_success "History cleared."
}
