#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Utility functions for path handling and selection.
# Author: CeleroLab
# License: MIT
# ==============================================================================

source "$(dirname "${BASH_SOURCE[0]}")/core.sh"

function fix_path_for_wsl() {
  local path="$1"
  if [ "$ENVIRONMENT" = "WSL" ]; then
    if [[ "$path" =~ ^[a-zA-Z]:\\ || "$path" =~ ^[a-zA-Z]:/ ]]; then
      path=$(echo "$path" | sed 's|\\|/|g')
      local drive_letter=$(echo "$path" | cut -c1 | tr 'A-Z' 'a-z')
      path="/mnt/$drive_letter${path:2}"
    fi
  fi
  # A leading "-" would be parsed as an option by ffprobe, basename, mkdir...
  [[ "$path" == -* ]] && path="./$path"
  echo "$path"
}

function absolutize_path() {
  local path="$1"
  [ -z "$path" ] && path="."

  if [[ "$path" == /* || "$path" =~ ^[a-zA-Z]:[/\\] ]]; then
    echo "$path"
    return 0
  fi

  if [ "$path" = "." ]; then
    echo "$PWD"
    return 0
  fi

  echo "$PWD/$path"
}

# rl_color <code>: a colour escape for use INSIDE a prompt that readline will draw (read -e -p).
# Readline must be told the escape takes no room (wrapped in \001..\002), otherwise it miscounts the
# prompt width and, when you press backspace, redraws the line and wipes the prompt. Without a
# terminal there is no readline, so the plain code is printed.
function rl_color() {
  if [ -t 0 ]; then
    printf '\001%b\002' "$1"
  else
    printf '%b' "$1"
  fi
}

function select_file_or_folder() {
  local prompt_msg="${1:-Select a file or folder to process:}"

  echo ""
  echo -e "  ${BOLD}${prompt_msg}${NC}"
  echo -e "  ${DIM}───────────────────────────────────────────${NC}"
  echo -e "  ${DIM}(TAB to autocomplete · empty = current dir)${NC}"
  echo ""

  local path_input=""

  if [[ -t 0 && -t 1 ]]; then
    # The prompt goes to readline (-p), not printf: readline has to know where it ends
    read -e -r -p "  $(rl_color "$BOLD")Path$(rl_color "$NC") $(rl_color "$DIM")›$(rl_color "$NC") " path_input
  else
    log_warning "Not an interactive terminal. Autocomplete not available."
    printf "  Path › "
    read -r path_input
  fi

  if [ -z "$path_input" ]; then
    path_input="."
  fi

  path_input=$(fix_path_for_wsl "$path_input")
  path_input=$(absolutize_path "$path_input")

  path_input="${path_input%\"}"
  path_input="${path_input#\"}"
  path_input="${path_input%\'}"
  path_input="${path_input#\'}"

  if [ ! -e "$path_input" ]; then
    echo ""
    log_error "The specified path does not exist: $path_input"
    return 1
  fi

  SELECTED_PATH="$path_input"
  return 0
}

function select_file_interactive() {
  local dir="${1:-.}"
  local prompt_msg="${2:-Select a video file:}"

  dir=$(fix_path_for_wsl "$dir")
  dir=$(absolutize_path "$dir")

  if [ ! -d "$dir" ]; then
    log_error "Directory not found: $dir"
    return 1
  fi

  echo ""
  echo -e "  ${BOLD}${prompt_msg}${NC}"
  echo -e "  ${DIM}───────────────────────────────────────────${NC}"
  echo -e "  ${DIM}(enter number, 'q' to cancel, '/text' to filter)${NC}"
  echo ""

  local files=()
  while IFS= read -r -d '' f; do
    files+=("$f")
  done < <(find "$dir" -maxdepth 1 -type f \( -name "*.mp4" -o -name "*.MP4" -o -name "*.mov" -o -name "*.MOV" -o -name "*.avi" -o -name "*.AVI" -o -name "*.mkv" -o -name "*.MKV" -o -name "*.webm" -o -name "*.WEBM" -o -name "*.m4v" -o -name "*.M4V" -o -name "*.wav" -o -name "*.WAV" -o -name "*.jpg" -o -name "*.jpeg" -o -name "*.png" -o -name "*.PNG" -o -name "*.gif" -o -name "*.GIF" \) -print0 2>/dev/null)

  if [ ${#files[@]} -eq 0 ]; then
    log_warning "No media files found in: $dir"
    return 1
  fi

  local filter=""
  while true; do
    local display_files=("${files[@]}")
    if [ -n "$filter" ]; then
      local filtered=()
      for f in "${files[@]}"; do
        if [[ "$(basename "$f")" == *"$filter"* ]]; then
          filtered+=("$f")
        fi
      done
      display_files=("${filtered[@]}")
    fi

    if [ ${#display_files[@]} -eq 0 ]; then
      echo -e "  ${DIM}No matches for '$filter'${NC}"
      filter=""
      continue
    fi

    for i in "${!display_files[@]}"; do
      local size
      size=$(stat -c%s "$f" 2>/dev/null | numfmt --to=iec 2>/dev/null || wc -c < "$f" 2>/dev/null | awk '{print $1 "B"}' 2>/dev/null || echo "")
      printf "  %2d.  %s\n" "$((i+1))" "$(basename "${display_files[$i]}")"
    done | head -50

    if [ ${#display_files[@]} -gt 50 ]; then
      echo -e "  ${DIM}... and $((${#display_files[@]} - 50)) more${NC}"
    fi

    echo ""
    printf "  ${BOLD}Select${NC} ${DIM}[1-${#display_files[@]}]${NC} ${DIM}›${NC} "
    read -r input

    [ -z "$input" ] && continue

    if [ "$input" = "q" ] || [ "$input" = "Q" ]; then
      return 1
    fi

    if [[ "$input" == /* ]] && [ ${#input} -gt 1 ]; then
      filter="${input:1}"
      continue
    fi

    if [ -z "$filter" ] && [[ "$input" =~ ^[0-9]+$ ]]; then
      if [ "$input" -ge 1 ] && [ "$input" -le "${#display_files[@]}" ]; then
        SELECTED_PATH="${display_files[$((input-1))]}"
        log_success "Selected: $(basename "$SELECTED_PATH")"
        return 0
      fi
    fi

    if [ -n "$filter" ]; then
      if [[ "$input" =~ ^[0-9]+$ ]]; then
        if [ "$input" -ge 1 ] && [ "$input" -le "${#display_files[@]}" ]; then
          SELECTED_PATH="${display_files[$((input-1))]}"
          filter=""
          log_success "Selected: $(basename "$SELECTED_PATH")"
          return 0
        fi
      fi
    fi

    log_error "Invalid selection."
  done
}

# vt_is_interactive: a person can answer a question. True inside the interactive menu (which sets
# VT_INTERACTIVE=1 even when input is piped, as in tests) or when both stdin and stdout are terminals.
function vt_is_interactive() {
  [ "${VT_INTERACTIVE:-0}" = "1" ] || { [ -t 0 ] && [ -t 1 ]; }
}

function confirm_action() {
  local prompt="${1:-Continue?}"
  local default="${2:-N}"

  local yn
  case "$default" in
    Y|y) prompt="$prompt [Y/n]" ;;
    N|n) prompt="$prompt [y/N]" ;;
  esac

  echo ""
  if [ -t 0 ] || [ "${VT_INTERACTIVE:-0}" = "1" ]; then
    printf "  %b " "${BOLD}${prompt}${NC} ${DIM}›${NC}"
    read -r yn || yn=""
  else
    yn="$default"
  fi
  yn=${yn:-$default}
  [[ "$yn" =~ ^[Yy]$ ]] && return 0 || return 1
}

# -- Input validation helpers ---------------------------------------------------
# Every value that ends up inside an ffmpeg filter string or a numeric context must
# pass through one of these, so user input can never inject filter options or code.

# require_uint <label> <value> [min] [max]: die unless value is an integer in range.
function require_uint() {
  local label="$1" value="$2" min="${3:-0}" max="${4:-2147483647}"
  if ! [[ "$value" =~ ^[0-9]+$ ]] || [ "${#value}" -gt 10 ] || [ "$value" -lt "$min" ] || [ "$value" -gt "$max" ]; then
    die "$label must be an integer between $min and $max (got '$value')."
  fi
}

# is_time_value <value>: SS, SS.mmm, MM:SS, HH:MM:SS(.mmm) or unit forms like 90s, 1m30s, 1h2m
function is_time_value() {
  [[ "$1" =~ ^[0-9]+(\.[0-9]+)?$ ]] || [[ "$1" =~ ^([0-9]+:)?[0-5]?[0-9]:[0-5]?[0-9](\.[0-9]+)?$ ]] || is_unit_time "$1"
}

# require_time <label> <value>: die unless value is a valid time.
function require_time() {
  is_time_value "$2" || die "$1 must be a time like 90, 01:30 or 00:01:30.5 (got '$2')."
}

# time_to_seconds <value>: print the time in seconds (decimal).
function time_to_seconds() {
  awk -v t="$1" 'BEGIN { n = split(t, a, ":"); s = 0; for (i = 1; i <= n; i++) s = s * 60 + a[i]; print s }'
}

# require_choice <label> <value> <allowed...>: die unless value is one of the allowed words.
function require_choice() {
  local label="$1" value="$2" opt
  shift 2
  for opt in "$@"; do
    [ "$value" = "$opt" ] && return 0
  done
  die "$label must be one of: $* (got '$value')."
}

# guard_output <input> <output>: refuse outputs that would clobber the input or be
# parsed by ffmpeg as an option. An empty output means "auto-generated" and is fine.
function guard_output() {
  local input="$1" output="$2"
  [ -z "$output" ] && return 0
  [[ "$output" == -* ]] && die "Output path must not start with '-' (use ./$output)."
  if [ "$input" = "$output" ] || [ "$input" -ef "$output" ]; then
    die "Output must be different from the input file: $output"
  fi
  return 0
}

# -- Friendly time and size formats --------------------------------------------

# is_unit_time <value>: 90s, 2m, 1h30m, 1m30.5s (at least one component)
function is_unit_time() {
  [[ -n "$1" && "$1" =~ ^([0-9]+h)?([0-9]+m)?([0-9]+(\.[0-9]+)?s)?$ ]]
}

# normalize_time <value>: unit forms become plain seconds (ffmpeg only understands
# s/ms/us suffixes); everything else (SS, MM:SS, HH:MM:SS) is passed through.
function normalize_time() {
  local v="$1"
  if is_unit_time "$v"; then
    awk -v t="$v" 'BEGIN {
      s = 0
      if (match(t, /[0-9]+h/)) { s += substr(t, RSTART, RLENGTH - 1) * 3600; t = substr(t, RSTART + RLENGTH) }
      if (match(t, /[0-9]+m/)) { s += substr(t, RSTART, RLENGTH - 1) * 60;   t = substr(t, RSTART + RLENGTH) }
      if (match(t, /[0-9.]+s/)) { s += substr(t, RSTART, RLENGTH - 1) }
      print s
    }'
  else
    printf '%s' "$v"
  fi
}

# is_size_value <value>: 500K, 50M, 1.5G (no unit means megabytes)
function is_size_value() {
  [[ "$1" =~ ^[0-9]+(\.[0-9]+)?[KkMmGg]?$ ]]
}

# size_to_kb <value>: integer kilobytes (K=1, M=1024, G=1048576)
function size_to_kb() {
  awk -v v="$1" 'BEGIN {
    unit = toupper(substr(v, length(v), 1))
    n = v + 0
    if (unit == "K") m = 1; else if (unit == "G") m = 1048576; else m = 1024
    printf "%d", n * m
  }'
}

# -- Media probing helpers ------------------------------------------------------

# get_video_dimensions <file>: "WIDTH,HEIGHT" of the first video stream
function get_video_dimensions() {
  ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$1" 2>/dev/null
}

# get_video_fps <file>: frame rate of the first video stream as a decimal (e.g. 29.970)
function get_video_fps() {
  ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate -of csv=p=0 "$1" 2>/dev/null \
    | awk -F/ 'NR == 1 { if ($2 > 0) printf "%.3f", $1 / $2; else printf "%s", $1 }'
}

# get_duration_seconds <file>: duration with decimals (empty if unknown)
function get_duration_seconds() {
  ffprobe -v error -show_entries format=duration -of csv=p=0 "$1" 2>/dev/null | head -n 1
}

# has_audio_stream <file>: success if the file has at least one audio stream
function has_audio_stream() {
  ffprobe -v error -select_streams a -show_entries stream=codec_type -of csv=p=0 "$1" 2>/dev/null | grep -q audio
}

# require_time_order <start> <end>: die unless end is after start (both already validated)
function require_time_order() {
  if awk -v s="$(time_to_seconds "$1")" -v e="$(time_to_seconds "$2")" 'BEGIN { exit !(e <= s) }'; then
    die "End time must be after start time."
  fi
}

# require_number <label> <value> <min> <max>: die unless value is a decimal number in range.
function require_number() {
  local label="$1" value="$2" min="$3" max="$4"
  if ! [[ "$value" =~ ^-?[0-9]+(\.[0-9]+)?$ ]] || ! awk -v v="$value" -v lo="$min" -v hi="$max" 'BEGIN { exit !(v >= lo && v <= hi) }'; then
    die "$label must be a number between $min and $max (got '$value')."
  fi
}
