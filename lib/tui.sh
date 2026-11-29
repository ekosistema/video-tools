#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0 — Interactive menu (TUI)
# Copyright (C) 2025 CeleroLab
#
# Description: Visual identity shared with CeleroLab's other tools (audio-tools):
# double-line cyan banner, magenta group headings, "%2s)" cyan keys, dim footer
# with the CeleroLab credit. Every colour comes from the palette in core.sh, so
# --no-color, NO_COLOR, TERM=dumb and pipes all fall back to plain text.
# ==============================================================================

TUI_BANNER_WIDTH=62
TUI_BOX_WIDTH=52
TUI_CELL_WIDTH=25
TUI_CREDIT="Maintained by CeleroLab — https://celerolab.com"

# Menu groups: "<heading>|<commands in display order>". Modules that are not listed
# here still appear, under "MORE", so a new module never disappears from the menu.
TUI_GROUPS=(
    "CUT & JOIN|trim split merge"
    "CONVERT & COMPRESS|compress convert-prores gif resize crop rotate speed"
    "AUDIO|extract-audio remove-audio normalize-audio remove-silence"
    "EFFECTS & FINISHING|stabilize watermark subtitles thumbnail randomize"
    "INSPECT|info"
)

# -- Primitives ------------------------------------------------------------------

# Clear the screen only on a real terminal (never in pipes, logs or CI)
function ui_clear() {
    if [ -t 1 ] && [ -n "${TERM:-}" ] && [ "${TERM}" != "dumb" ]; then
        clear 2>/dev/null || true
    fi
}

# _tui_rule <count> <char>
function _tui_rule() {
    local pad
    printf -v pad '%*s' "$1" ''
    printf '%s' "${pad// /$2}"
}

# One centred banner line inside the double frame: ║  text  ║
function _tui_banner_line() {
    local text="$1" style="${2:-$BRIGHT_WHITE}" width="$TUI_BANNER_WIDTH"
    local left=$(( (width - ${#text}) / 2 ))
    local right=$(( width - ${#text} - left ))
    printf '%b║%b%*s%b%s%b%*s%b║%b\n' "$CYAN" "$NC" "$left" "" "$style" "$text" "$NC" "$right" "" "$CYAN" "$NC"
}

# Framed screen title: tui_box "Convert Audio"
function tui_box() {
    local title="$1" width="$TUI_BOX_WIDTH"
    printf '%b╔%s╗%b\n' "$CYAN" "$(_tui_rule "$width" '═')" "$NC"
    printf '%b║%b  %b%s%b%*s%b║%b\n' "$CYAN" "$NC" "$BRIGHT_WHITE" "$title" "$NC" "$(( width - 2 - ${#title} ))" "" "$CYAN" "$NC"
    printf '%b╚%s╝%b\n' "$CYAN" "$(_tui_rule "$width" '═')" "$NC"
}

function tui_heading() {
    printf '  %b%s%b\n' "${BOLD}${MAGENTA}" "$1" "$NC"
}

# tui_item <key> <label>: one full-width entry
function tui_item() {
    printf '  %b%2s)%b  %s\n' "$CYAN" "$1" "$NC" "$2"
}

# tui_read <variable> <hint>: asks "Choice [hint] ›" through readline, so backspace and the arrow keys
# edit only what was typed and the prompt stays put. Returns non-zero at end of input.
function tui_read() {
    local __var="$1" __prompt
    __prompt="  $(rl_color "$BOLD")Choice$(rl_color "$NC") $(rl_color "$DIM")[$2]$(rl_color "$NC") $(rl_color "$CYAN")›$(rl_color "$NC") "
    if [ -t 0 ]; then
        read -e -r -p "$__prompt" "$__var"
    else
        printf '%s' "$__prompt"
        read -r "$__var"
    fi
}

function tui_pause() {
    printf '\n  %bPress ENTER to continue...%b' "$DIM" "$NC"
    read -r _
}

function tui_footer() {
    printf '  %b%s%b\n' "$DIM" "$(_tui_rule 53 '─')" "$NC"
    printf '  %b%s%b\n' "$DIM" "$TUI_CREDIT" "$NC"
}

function tui_banner() {
    printf '%b╔%s╗%b\n' "$CYAN" "$(_tui_rule "$TUI_BANNER_WIDTH" '═')" "$NC"
    _tui_banner_line "Video Tools v${VERSION}" "$BOLD"
    _tui_banner_line "Modular FFmpeg toolkit for the terminal" "$DIM"
    printf '%b╚%s╝%b\n' "$CYAN" "$(_tui_rule "$TUI_BANNER_WIDTH" '═')" "$NC"
}

# -- Menu ------------------------------------------------------------------------

# Entries waiting to be printed for the current group (key and label arrays)
TUI_CELL_KEYS=()
TUI_CELL_LABELS=()

# _tui_cell <key> <label> [last]: padded to a fixed width, except the last cell of a row
function _tui_cell() {
    if [ -n "$3" ]; then
        printf '  %b%2s)%b  %s' "$CYAN" "$1" "$NC" "${2:0:$TUI_CELL_WIDTH}"
    else
        printf '  %b%2s)%b  %-*s' "$CYAN" "$1" "$NC" "$TUI_CELL_WIDTH" "${2:0:$TUI_CELL_WIDTH}"
    fi
}

# Print the pending entries: two columns (filled top to bottom) when the terminal is
# wide enough, otherwise one per line.
function _tui_flush_cells() {
    local n=${#TUI_CELL_KEYS[@]} cols rows r
    [ "$n" -eq 0 ] && return
    cols=${COLUMNS:-$(tput cols 2>/dev/null || echo 80)}
    if [ "$cols" -ge $(( TUI_BANNER_WIDTH + 4 )) ] && [ "$n" -gt 1 ]; then
        rows=$(( (n + 1) / 2 ))
        for ((r = 0; r < rows; r++)); do
            if [ $((r + rows)) -lt "$n" ]; then
                _tui_cell "${TUI_CELL_KEYS[$r]}" "${TUI_CELL_LABELS[$r]}"
                _tui_cell "${TUI_CELL_KEYS[$((r + rows))]}" "${TUI_CELL_LABELS[$((r + rows))]}" last
            else
                _tui_cell "${TUI_CELL_KEYS[$r]}" "${TUI_CELL_LABELS[$r]}" last
            fi
            echo ""
        done
    else
        for ((r = 0; r < n; r++)); do
            tui_item "${TUI_CELL_KEYS[$r]}" "${TUI_CELL_LABELS[$r]}"
        done
    fi
    TUI_CELL_KEYS=()
    TUI_CELL_LABELS=()
}

# Fill TUI_ITEMS ("<group>|<module index>") in display order; the position is the menu number.
function tui_build_menu() {
    TUI_ITEMS=()
    local -A placed=()
    local entry group cmds cmd j
    for entry in "${TUI_GROUPS[@]}"; do
        group="${entry%%|*}"
        cmds="${entry#*|}"
        for cmd in $cmds; do
            for ((j = 0; j < ${#MODULE_CMDS[@]}; j++)); do
                if [ "${MODULE_CMDS[$j]}" = "$cmd" ]; then
                    TUI_ITEMS+=("$group|$j")
                    placed[$j]=1
                fi
            done
        done
    done
    for ((j = 0; j < ${#MODULE_CMDS[@]}; j++)); do
        [ -z "${placed[$j]}" ] && TUI_ITEMS+=("MORE|$j")
    done
}

function tui_main_menu() {
    ui_clear
    tui_banner
    echo ""

    local i current="" group idx
    for i in "${!TUI_ITEMS[@]}"; do
        group="${TUI_ITEMS[$i]%%|*}"
        idx="${TUI_ITEMS[$i]#*|}"
        if [ "$group" != "$current" ]; then
            _tui_flush_cells
            [ -n "$current" ] && echo ""
            tui_heading "$group"
            current="$group"
        fi
        TUI_CELL_KEYS+=("$((i + 1))")
        TUI_CELL_LABELS+=("${MODULE_NAMES[$idx]}")
    done
    _tui_flush_cells

    echo ""
    tui_heading "SESSION"
    TUI_CELL_KEYS=(b h c d)
    TUI_CELL_LABELS=("Batch queue" "History" "Configuration" "Doctor")
    _tui_flush_cells
    tui_item 0 "Exit"
    echo ""
    tui_footer
    echo ""
}

# Open one module's screen: title box, one-line description, then the module's own flow
function tui_run_module() {
    local idx="$1"
    ui_clear
    tui_box "${MODULE_NAMES[$idx]}"
    printf '  %b%s%b\n' "$DIM" "${MODULE_DESCS[$idx]}" "$NC"
    echo ""
    (
        source "${MODULE_FILES[$idx]}"
        module_run
    )
    tui_pause
}

function tui_goodbye() {
    echo ""
    printf '  %bThanks for using Video Tools · CeleroLab%b\n' "$DIM" "$NC"
    echo ""
}


# -- Configuration screen --------------------------------------------------------------

# Decide the hardware encoder for modules started from the menu. Never exits: a saved choice that
# does not work on this machine is reported and the CPU is used instead.
function tui_apply_hwaccel() {
    local mode="${VT_HWACCEL:-auto}"
    unset VT_HW_KIND VT_HW_AUTO
    case "$mode" in
        auto)
            # decided lazily, like on the command line
            VT_HW_AUTO=1
            [ -n "${VT_HW_CACHE:-}" ] || { vt_mktemp; VT_HW_CACHE="$REPLY"; }
            : > "$VT_HW_CACHE"
            ;;
        off|"") VT_HW_KIND="" ;;
        *)
            if ! vt_hw_probe "$mode"; then
                log_warning "GPU encoding '$mode' is saved but not usable on this machine: using the CPU."
                VT_HW_KIND=""
            else
                vt_resolve_hwaccel "$mode" quiet
            fi ;;
    esac
}

# tui_config_value <key>: the current value as shown on the screen (defaults spelled out)
function tui_config_value() {
    local key="$1" v
    v="$(config_get "$key")"
    case "$key" in
        output-dir)  [ -n "$v" ] && printf '%s' "$v" || printf 'next to each original  (default)' ;;
        parallel)    [ -n "$v" ] && printf '%s' "$v" || printf 'automatic  (default)' ;;
        crf)         [ -n "$v" ] && printf '%s' "$v" || printf '23  (default)' ;;
        prefer-h265) [ -n "$v" ] && printf '%s' "$v" || printf 'no  (default)' ;;
        hwaccel)
            local mode="${v:-auto}" kind=""
            if [ -z "$v" ]; then printf 'auto  (default)'; else printf '%s' "$v"; fi
            case "$mode" in
                auto)
                    kind="$(vt_auto_hw_kind quiet)"
                    if [ -n "$kind" ]; then printf '  ->  using %s' "$kind"; else printf '  ->  CPU (no usable GPU found)'; fi ;;
                off) ;;
                *) [ -n "${VT_HW_KIND:-}" ] && printf '  ->  using %s' "$VT_HW_KIND" ;;
            esac ;;
    esac
}

function tui_config_draw() {
    local msg="$1"
    ui_clear
    tui_box "Configuration"
    echo ""
    local i key env
    local -a keys=(output-dir parallel crf prefer-h265 hwaccel)
    local -a labels=("Output folder" "Parallel jobs" "Default quality (CRF)" "Prefer H.265" "GPU encoding")
    for i in "${!keys[@]}"; do
        key="${keys[$i]}"
        printf '  %b%2s)%b  %-22s %b%s%b\n' "$CYAN" "$((i + 1))" "$NC" "${labels[$i]}" "$BRIGHT_WHITE" "$(tui_config_value "$key")" "$NC"
        env="$(config_env_override "$key")"
        [ -n "$env" ] && printf '        %bset by %s in the environment: it wins over what you save here%b\n' "$DIM" "$env" "$NC"
    done
    echo ""
    tui_item r "Reset everything to the defaults"
    tui_item 0 "Back"
    echo ""
    printf '  %bSaved in %s%b\n' "$DIM" "$CONFIG_FILE" "$NC"
    [ -n "$msg" ] && printf '\n  %b\n' "$msg"
    echo ""
}

# tui_config_ask <explanation lines...>: asks for a value; the answer is left in REPLY.
# Enter keeps the current value (returns 1), "-" clears it (REPLY empty, returns 0).
function tui_config_ask() {
    local line answer prompt
    for line in "$@"; do printf '  %b%s%b\n' "$DIM" "$line" "$NC"; done
    echo ""
    prompt="  $(rl_color "$BOLD")New value$(rl_color "$NC") $(rl_color "$DIM")(Enter keeps it, - restores the default)$(rl_color "$NC") $(rl_color "$CYAN")›$(rl_color "$NC") "
    if [ -t 0 ]; then
        read -e -r -p "$prompt" answer || return 1
    else
        printf '%s' "$prompt"
        read -r answer || return 1
    fi
    [ -z "$answer" ] && return 1
    [ "$answer" = "-" ] && answer=""
    REPLY="$answer"
    return 0
}

# tui_config_choose <title> <options...>: numbered list; the first word of the chosen option is left in
# REPLY. Returns 1 when cancelled.
function tui_config_choose() {
    local title="$1" n=1 opt pick
    shift
    local -a args=("$@")
    echo ""
    tui_heading "$title"
    for opt in "${args[@]}"; do
        tui_item "$n" "$opt"
        n=$((n + 1))
    done
    echo ""
    if [ -t 0 ]; then
        read -e -r -p "  $(rl_color "$BOLD")Pick one$(rl_color "$NC") $(rl_color "$DIM")(Enter cancels)$(rl_color "$NC") $(rl_color "$CYAN")›$(rl_color "$NC") " pick || return 1
    else
        printf '  Pick one (Enter cancels) › '
        read -r pick || return 1
    fi
    { [[ "$pick" =~ ^[0-9]+$ ]] && [ "$pick" -ge 1 ] && [ "$pick" -le "${#args[@]}" ]; } || return 1
    REPLY="${args[$((pick - 1))]}"
    REPLY="${REPLY%% *}"
    return 0
}

# tui_config_edit <key>: edit one setting; the outcome message is left in TUI_CONFIG_MSG
function tui_config_edit() {
    local key="$1" value="" cpus kind note
    local -a opts=()
    TUI_CONFIG_MSG=""
    echo ""
    case "$key" in
        output-dir)
            tui_config_ask "Folder where default-named results are saved." \
                           "Leave it unset to save next to each original file." \
                           "Example: ~/Videos/out" || { TUI_CONFIG_MSG="${DIM}Kept as it was.${NC}"; return; }
            value="${REPLY/#\~/$HOME}"
            ;;
        parallel)
            cpus="$(detect_cpu_count)"
            tui_config_ask "How many files of a folder are processed at the same time (1 to 256)." \
                           "Unset = automatic. This machine has $cpus CPU threads." \
                           "More jobs finish a folder sooner but use more CPU and memory." || { TUI_CONFIG_MSG="${DIM}Kept as it was.${NC}"; return; }
            value="$REPLY"
            ;;
        crf)
            tui_config_ask "Default quality for compress (0 to 51). Lower = better quality, bigger file." \
                           "18 is very high quality, 23 is the usual balance, 28 gives small files." || { TUI_CONFIG_MSG="${DIM}Kept as it was.${NC}"; return; }
            value="$REPLY"
            ;;
        prefer-h265)
            tui_config_choose "Prefer H.265 for compress?" "yes  smaller files, slower, needs a modern player" "no   H.264, plays everywhere" \
                || { TUI_CONFIG_MSG="${DIM}Kept as it was.${NC}"; return; }
            value="$REPLY"
            ;;
        hwaccel)
            echo "  Checking which encoders work on this machine..."
            opts=("auto          use the GPU when one works, otherwise the CPU (default)" "off           always encode on the CPU (libx264/libx265)")
            for kind in $VT_HW_KINDS; do
                if vt_hw_probe "$kind"; then note="available"; else note="not available here"; fi
                opts+=("$(printf '%-13s (%s)' "$kind" "$note")")
            done
            tui_config_choose "GPU encoding" "${opts[@]}" || { TUI_CONFIG_MSG="${DIM}Kept as it was.${NC}"; return; }
            value="$REPLY"
            case "$value" in
                nvenc|videotoolbox|qsv)
                    if ! vt_hw_probe "$value"; then
                        TUI_CONFIG_MSG="${YELLOW}$value does not work on this machine, so it was not saved.${NC}"
                        return
                    fi ;;
            esac
            ;;
    esac

    if ! config_set "$key" "$value" 2>/dev/null; then
        case "$key" in
            parallel) TUI_CONFIG_MSG="${RED}Not saved: use a whole number from 1 to 256.${NC}" ;;
            crf)      TUI_CONFIG_MSG="${RED}Not saved: use a whole number from 0 to 51.${NC}" ;;
            *)        TUI_CONFIG_MSG="${RED}Not saved: that value is not valid.${NC}" ;;
        esac
        return
    fi
    save_config >/dev/null

    # Make it count for the rest of this session, not only the next start
    PARALLEL_JOBS="${CONFIG_PARALLEL_JOBS:-0}"
    if [ "$key" = "hwaccel" ]; then
        VT_HWACCEL="${CONFIG_HWACCEL:-auto}"
        tui_apply_hwaccel
    fi
    TUI_CONFIG_MSG="${GREEN}Saved.${NC}"
}

function tui_config_menu() {
    local choice msg=""
    while true; do
        tui_config_draw "$msg"
        msg=""
        tui_read choice "1-5, R, 0" || return 1
        case "$choice" in
            "") continue ;;
            0|q|Q) return 0 ;;
            1) tui_config_edit output-dir ;;
            2) tui_config_edit parallel ;;
            3) tui_config_edit crf ;;
            4) tui_config_edit prefer-h265 ;;
            5) tui_config_edit hwaccel ;;
            r|R)
                if confirm_action "Reset every setting to its default?" "N"; then
                    config_reset >/dev/null
                    PARALLEL_JOBS=0
                    VT_HWACCEL="auto"
                    tui_apply_hwaccel
                    TUI_CONFIG_MSG="${GREEN}Everything is back to the defaults.${NC}"
                else
                    TUI_CONFIG_MSG="${DIM}Nothing changed.${NC}"
                fi
                ;;
            *) TUI_CONFIG_MSG="${RED}Pick 1 to 5, R or 0.${NC}" ;;
        esac
        msg="$TUI_CONFIG_MSG"
    done
}

# Main loop. Returns the exit status for the program.
function tui_run() {
    # Questions inside the menu are answered by a person even if input is piped
    VT_INTERACTIVE=1
    tui_apply_hwaccel
    tui_build_menu
    local max_opt="${#TUI_ITEMS[@]}" option

    while true; do
        tui_main_menu
        if ! tui_read option "1-${max_opt}, B, H, C, D, 0"; then
            echo ""
            log_error "No input available for the interactive menu (stdin is closed). Use a command instead, e.g. 'video-tools --help'."
            return 1
        fi

        case "$option" in
            0|q|Q|quit|exit) tui_goodbye; return 0 ;;
            b|B)
                ui_clear; tui_box "Batch Queue"; echo ""
                queue_load_from_file
                queue_interactive_menu
                ;;
            h|H)
                ui_clear; tui_box "History"
                history_show
                tui_pause
                ;;
            c|C)
                tui_config_menu
                ;;
            d|D)
                ui_clear
                handle_doctor_command
                tui_pause
                ;;
            *)
                if [[ "$option" =~ ^[0-9]+$ ]] && [ "$option" -ge 1 ] && [ "$option" -le "$max_opt" ]; then
                    tui_run_module "${TUI_ITEMS[$((option - 1))]#*|}"
                else
                    echo ""
                    log_error "Invalid choice. Pick a number from 1 to ${max_opt}, or B, H, C, D, 0."
                    sleep 1
                fi
                ;;
        esac
    done
}
