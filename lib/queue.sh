#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0 — Batch Queue Library
# Copyright (C) 2025 CeleroLab
#
# Description: Queue multiple operations and run them in sequence.
#
# Queue items are stored one per line as fields joined by a unit separator
# (module, description, arg1, arg2, ...). Arguments are never re-parsed by a
# shell, so spaces, quotes and metacharacters in file names are safe.
# ==============================================================================

QUEUE_FILE="$CONFIG_DIR/queue"
QUEUE_ITEMS=()
QUEUE_SEP=$'\x1f'

function queue_init() {
    ensure_config_dir
    QUEUE_ITEMS=()
    [ -f "$QUEUE_FILE" ] && rm -f "$QUEUE_FILE"
}

function queue_add() {
    local module_name="$1"
    local description="$2"
    shift 2

    if ! [[ "$module_name" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
        log_error "Invalid module name for queue: $module_name"
        return 1
    fi

    local item="${module_name}${QUEUE_SEP}${description}" arg
    for arg in "$@"; do
        item+="${QUEUE_SEP}${arg}"
    done
    if [[ "$item" == *$'\n'* ]]; then
        log_error "Queue entries cannot contain newlines."
        return 1
    fi
    if [[ "$description" == *"$QUEUE_SEP"* ]]; then
        log_error "Queue description contains a reserved character."
        return 1
    fi

    QUEUE_ITEMS+=("$item")
    echo "$item" >> "$QUEUE_FILE"
    log_success "Added to queue: $description"
}

# Split a stored item into QUEUE_MODULE, QUEUE_DESC and the QUEUE_ARGS array.
function queue_parse_item() {
    local -a parts
    IFS="$QUEUE_SEP" read -r -a parts <<< "$1"
    QUEUE_MODULE="${parts[0]}"
    QUEUE_DESC="${parts[1]}"
    QUEUE_ARGS=("${parts[@]:2}")
}

function queue_remove() {
    local index="$1"
    if [ "$index" -ge 0 ] && [ "$index" -lt "${#QUEUE_ITEMS[@]}" ]; then
        unset "QUEUE_ITEMS[$index]"
        QUEUE_ITEMS=("${QUEUE_ITEMS[@]}")
        queue_save_to_file
        log_info "Removed item $((index + 1)) from queue."
    else
        log_error "Invalid queue index."
    fi
}

function queue_save_to_file() {
    : > "$QUEUE_FILE"
    for item in "${QUEUE_ITEMS[@]}"; do
        echo "$item" >> "$QUEUE_FILE"
    done
}

function queue_load_from_file() {
    QUEUE_ITEMS=()
    [ -f "$QUEUE_FILE" ] || return
    while IFS= read -r line; do
        [ -n "$line" ] && QUEUE_ITEMS+=("$line")
    done < "$QUEUE_FILE"
}

function queue_list() {
    if [ ${#QUEUE_ITEMS[@]} -eq 0 ]; then
        log_info "Queue is empty."
        return
    fi
    echo ""
    for i in "${!QUEUE_ITEMS[@]}"; do
        queue_parse_item "${QUEUE_ITEMS[$i]}"
        printf "  %2d. %s\n" "$((i+1))" "$QUEUE_DESC"
    done
    echo ""
    log_info "Total: ${#QUEUE_ITEMS[@]} job(s) in queue"
}

function queue_run_all() {
    if [ ${#QUEUE_ITEMS[@]} -eq 0 ]; then
        log_warning "Queue is empty. Add items first."
        return
    fi

    local vt_bin="${VT_BIN:-video-tools}"

    log_info "Starting batch execution of ${#QUEUE_ITEMS[@]} job(s)..."
    echo ""

    for i in "${!QUEUE_ITEMS[@]}"; do
        queue_parse_item "${QUEUE_ITEMS[$i]}"

        echo -e "  ${BOLD}[Job $((i+1))/${#QUEUE_ITEMS[@]}]${NC} $QUEUE_DESC"
        echo -e "  ${DIM}video-tools $QUEUE_MODULE ${QUEUE_ARGS[*]}${NC}"
        echo ""

        if ! "$vt_bin" "$QUEUE_MODULE" "${QUEUE_ARGS[@]}"; then
            log_error "Job $((i+1)) failed. Stopping queue."
            return 1
        fi
        echo ""
    done

    log_success "All ${#QUEUE_ITEMS[@]} job(s) completed."
    rm -f "$QUEUE_FILE"
    QUEUE_ITEMS=()
}

# Prompt for one job (command + arguments) and add it to the queue
function queue_prompt_add() {
    local cmd args_line
    printf '  Command (for example trim): '
    read -r cmd
    [ -z "$cmd" ] && return
    if [ -z "${MODULE_COMMANDS[$cmd]}" ]; then
        log_error "Unknown command: $cmd"
        return
    fi
    printf '  Arguments (for example -i clip.mp4 -s 0 -e 30; no spaces inside names): '
    read -r args_line
    [ -z "$args_line" ] && { log_error "A job needs arguments."; return; }
    local -a args
    read -r -a args <<< "$args_line"
    queue_add "$cmd" "$cmd ${args[*]}" "${args[@]}"
}

function queue_interactive_menu() {
    while true; do
        queue_list
        echo ""
        tui_item 1 "Add a job"
        tui_item 2 "Run all queued jobs"
        tui_item 3 "Clear the queue"
        tui_item 0 "Back to the main menu"
        echo ""
        tui_read opt "0-3" || return 1

        case "$opt" in
            1) queue_prompt_add ;;
            2) queue_run_all; tui_pause; return 2 ;;
            3) queue_init; log_info "Queue cleared." ;;
            0|q|Q) return 1 ;;
            *) log_error "Invalid option." ;;
        esac
    done
}
