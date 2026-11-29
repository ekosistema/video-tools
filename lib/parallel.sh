#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0 — Parallel Processing Library
# Copyright (C) 2025 CeleroLab
#
# Description: Run N jobs simultaneously with exit code tracking.
#
# Jobs are NOT shell strings (no eval). Each job is one argument built with
# parallel_job, which joins a command and its arguments with a unit separator:
#
#   declare -a results
#   run_parallel results "$(parallel_job compress_single_file "$f" 23 "")" ...
#
# The command can be a function or an executable; results[i] is its exit code.
# ==============================================================================

PARALLEL_SEP=$'\x1f'

function detect_cpu_count() {
    case "$(uname -s)" in
        Linux*)   nproc 2>/dev/null || grep -c ^processor /proc/cpuinfo 2>/dev/null || echo 2 ;;
        Darwin*)  sysctl -n hw.ncpu 2>/dev/null || echo 2 ;;
        MINGW*|MSYS*)  echo "${NUMBER_OF_PROCESSORS:-4}" ;;
        *)        echo 2 ;;
    esac
}

# Encode a command and its arguments as a single job string.
function parallel_job() {
    local out="$1" arg
    shift
    for arg in "$@"; do
        out+="${PARALLEL_SEP}${arg}"
    done
    printf '%s' "$out"
}

function run_parallel() {
    local max_jobs="${PARALLEL_JOBS:-$(detect_cpu_count)}"
    local -n results_ref=$1
    shift
    local jobs_list=("$@")
    local total=${#jobs_list[@]}

    [ "$total" -eq 0 ] && return 0
    [[ "$max_jobs" =~ ^[0-9]+$ ]] && [ "$max_jobs" -ge 1 ] || max_jobs=1

    local -a argv
    local idx

    if [ "$max_jobs" -le 1 ]; then
        for ((idx = 0; idx < total; idx++)); do
            IFS="$PARALLEL_SEP" read -r -a argv <<< "${jobs_list[$idx]}"
            "${argv[@]}"
            results_ref[$idx]=$?
        done
        return 0
    fi

    log_info "Processing $total jobs with $max_jobs parallel workers..."

    # Each worker records its own exit status in a file, so nothing depends on
    # reaping order (wait -n does not report which job finished).
    local status_dir
    status_dir="$(mktemp -d)" || return 1

    local launched=0
    for ((idx = 0; idx < total; idx++)); do
        while [ "$(jobs -rp | wc -l)" -ge "$max_jobs" ]; do
            wait -n 2>/dev/null || sleep 0.2
        done
        IFS="$PARALLEL_SEP" read -r -a argv <<< "${jobs_list[$idx]}"
        (
            "${argv[@]}"
            echo $? > "$status_dir/$idx"
        ) &
        ((launched++))
        printf "\r  Progress: %d/%d started" "$launched" "$total" >&2
    done
    wait
    echo "" >&2

    local failed=0 code
    for ((idx = 0; idx < total; idx++)); do
        code=$(cat "$status_dir/$idx" 2>/dev/null)
        results_ref[$idx]="${code:-1}"
        [ "${code:-1}" -ne 0 ] && ((failed++))
    done
    rm -rf "$status_dir"

    if [ "$failed" -eq 0 ]; then
        log_success "All $total jobs completed."
    else
        log_error "$failed of $total jobs failed."
        return 1
    fi
}
