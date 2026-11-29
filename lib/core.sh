#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Core library functions for logging and environment detection.
# Author: CeleroLab
# License: MIT
# ==============================================================================

# Constants
# Version comes from the VERSION file (fallback if missing, e.g. partial installs)
VT_ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)"
VERSION="$(tr -d "[:space:]" < "$VT_ROOT_DIR/VERSION" 2>/dev/null)"
VERSION="${VERSION:-3.0.0}"

# Per-run failure counter: modules call vt_fail and module_run_args ends with vt_status
VT_FAILED=0
function vt_fail() { VT_FAILED=$((VT_FAILED + 1)); }
function vt_status() { [ "$VT_FAILED" -eq 0 ]; }

# Colors & styles
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
BRIGHT_WHITE='\033[1;37m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

function detect_environment() {
  if [[ "$OSTYPE" == "darwin"* ]]; then
    ENVIRONMENT="MACOS"
  elif grep -qEi "(Microsoft|WSL)" /proc/version &> /dev/null; then
    ENVIRONMENT="WSL"
  else
    ENVIRONMENT="UNIX"
  fi
  export ENVIRONMENT
}

function check_tty() {
  if [ -t 0 ]; then
    return 0
  else
    return 1
  fi
}

function log_info() {
  echo -e "  ${BLUE}${BOLD}INFO   ${NC}${BLUE}$1${NC}"
}

function log_success() {
  echo -e "  ${GREEN}${BOLD}OK     ${NC}${GREEN}$1${NC}"
}

function log_warning() {
  echo -e "  ${YELLOW}${BOLD}WARN   ${NC}${YELLOW}$1${NC}"
}

function log_error() {
  echo -e "  ${RED}${BOLD}ERR    ${NC}${RED}$1${NC}" >&2
}

function die() {
  log_error "$1"
  exit 1
}

function check_dependency() {
  local cmd=$1
  if ! command -v "$cmd" &> /dev/null; then
     if [ "$2" == "required" ]; then
        die "Error: Required command '$cmd' is not installed."
     else
        log_warning "Command '$cmd' not found. Some features may not work."
        return 1
     fi
  fi
  return 0
}

function show_version() {
  echo "Video Tools $VERSION"
  echo "Copyright (C) 2025 CeleroLab"
  echo "License: MIT"
}

function apply_color_mode() {
  # Colors are off when requested (--no-color or the NO_COLOR convention), when
  # TERM is dumb, or when neither stdout nor stderr is a terminal (pipes, logs, CI).
  local off=0
  [ "${NO_COLOR:-0}" != "0" ] && off=1
  [ "${TERM:-}" = "dumb" ] && off=1
  [ ! -t 1 ] && [ ! -t 2 ] && off=1
  # Explicit override: VIDEO_TOOLS_COLOR=never|always (NO_COLOR still wins over always)
  case "${VIDEO_TOOLS_COLOR:-auto}" in
    never)  off=1 ;;
    always) [ "${NO_COLOR:-0}" = "0" ] && off=0 ;;
  esac
  if [ "$off" -eq 1 ]; then
    RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; MAGENTA=''; BRIGHT_WHITE=''; NC=''
    BOLD=''; DIM=''
  fi
}

# -- JSON output mode -----------------------------------------------------------

JSON_MODE=${JSON_MODE:-0}

function log_json() {
  [ "$JSON_MODE" -eq 0 ] && return
  local msg="$1"
  echo "$msg"
}

# Escape a string for use inside a JSON string literal
function json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\t'/\\t}"
  printf '%s' "$s"
}

function json_result() {
  local status="$1"
  shift
  local data=""
  local sep=""
  for kv in "$@"; do
    local key="${kv%%=*}"
    local val="${kv#*=}"
    data="${data}${sep}\"$(json_escape "$key")\":\"$(json_escape "$val")\""
    sep=","
  done
  echo "{\"status\":\"$(json_escape "$status")\",${data}}"
}

function json_error() {
  echo "{\"status\":\"error\",\"error\":\"$(json_escape "$1")\"}" >&2
}

# Where info, success and warning messages go: stdout, or stderr in --pipe mode (set by bin/video-tools)
VT_LOG_FD=1

# Override log functions for JSON mode
function log_info() {
  [ "${QUIET:-0}" = "1" ] && return 0
  if [ "$JSON_MODE" -eq 1 ]; then
    echo "{\"type\":\"info\",\"message\":\"$(json_escape "$1")\"}" >&2
  else
    echo -e "  ${BLUE}${BOLD}INFO   ${NC}${BLUE}$1${NC}" >&"${VT_LOG_FD:-1}"
  fi
}

function log_success() {
  [ "${QUIET:-0}" = "1" ] && return 0
  if [ "$JSON_MODE" -eq 1 ]; then
    echo "{\"type\":\"success\",\"message\":\"$(json_escape "$1")\"}" >&2
  else
    echo -e "  ${GREEN}${BOLD}OK     ${NC}${GREEN}$1${NC}" >&"${VT_LOG_FD:-1}"
  fi
}

function log_warning() {
  [ "${QUIET:-0}" = "1" ] && return 0
  if [ "$JSON_MODE" -eq 1 ]; then
    echo "{\"type\":\"warning\",\"message\":\"$(json_escape "$1")\"}" >&2
  else
    echo -e "  ${YELLOW}${BOLD}WARN   ${NC}${YELLOW}$1${NC}" >&"${VT_LOG_FD:-1}"
  fi
}

function log_error() {
  if [ "$JSON_MODE" -eq 1 ]; then
    echo "{\"type\":\"error\",\"message\":\"$(json_escape "$1")\"}" >&2
  else
    echo -e "  ${RED}${BOLD}ERR    ${NC}${RED}$1${NC}" >&2
  fi
}
