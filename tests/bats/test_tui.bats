# Interactive menu (TUI): identity, layout, navigation and colour handling.

setup() {
    load "helpers"
    export XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/xdg"
    unset NO_COLOR VIDEO_TOOLS_COLOR VIDEO_TOOLS_HWACCEL
}

# menu <stdin text> [env assignments...]: run the menu with the given keystrokes
menu() {
    local input="$1"
    shift
    printf '%b' "$input" | env COLUMNS=80 "$@" bash "$PROJECT_ROOT/bin/video-tools" 2>&1
}

@test "tui: banner shows the version and the CeleroLab credit" {
    run menu '0\n'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Video Tools v$(tr -d '[:space:]' < "$PROJECT_ROOT/VERSION")"* ]]
    [[ "$output" == *"Modular FFmpeg toolkit for the terminal"* ]]
    [[ "$output" == *"Maintained by CeleroLab — https://celerolab.com"* ]]
    [[ "$output" == *"╔"* && "$output" == *"╚"* ]]
}

@test "tui: exiting says thanks and credits CeleroLab" {
    run menu '0\n'
    [[ "$output" == *"Thanks for using Video Tools · CeleroLab"* ]]
}

@test "tui: commands are grouped under headings" {
    run menu '0\n'
    for heading in "CUT & JOIN" "CONVERT & COMPRESS" "AUDIO" "EFFECTS & FINISHING" "INSPECT" "SESSION"; do
        [[ "$output" == *"$heading"* ]] || { echo "missing heading: $heading"; false; }
    done
}

@test "tui: every module appears exactly once with a number" {
    run menu '0\n'
    # numbered entries start at 1; "0)  Exit" is not a module
    count=$(printf '%s\n' "$output" | grep -oE '[1-9][0-9]*\)  [A-Z]' | wc -l)
    modules=$(grep -lE '^MODULE_NAME=' "$PROJECT_ROOT"/modules/[!_]*.sh | wc -l)
    [ "$count" -eq "$modules" ]
}

@test "tui: choosing a number opens that module's screen" {
    num=$(menu '0\n' | grep -oE '[0-9]+\)  Media Info' | grep -oE '^[0-9]+')
    [ -n "$num" ]
    run menu "${num}\n\n\n0\n"
    [[ "$output" == *"║  Media Info"* ]]
    [[ "$output" == *"Show codec, resolution"* ]]
}

@test "tui: wide terminals use two columns, narrow ones one" {
    run menu '0\n'
    printf '%s\n' "$output" | grep -qE '1\)  Trim Video +3\)  Merge Videos'
    wide=$(printf '0\n' | env COLUMNS=50 bash "$PROJECT_ROOT/bin/video-tools" 2>&1)
    ! printf '%s\n' "$wide" | grep -qE '1\)  Trim Video +3\)'
    [[ "$wide" == *"3)  Merge Videos"* ]]
}

@test "tui: no escape sequences when output is not a terminal" {
    run menu '0\n'
    [[ "$output" != *$'\033'* ]]
}

@test "tui: VIDEO_TOOLS_COLOR=always draws the cyan frame and magenta headings" {
    run menu '0\n' VIDEO_TOOLS_COLOR=always
    [[ "$output" == *$'\033[0;36m'* ]]
    [[ "$output" == *$'\033[0;35m'* ]]
}

@test "tui: NO_COLOR wins over VIDEO_TOOLS_COLOR=always" {
    run menu '0\n' VIDEO_TOOLS_COLOR=always NO_COLOR=1
    [[ "$output" != *$'\033'* ]]
}

@test "tui: closed stdin exits with an explanation instead of looping" {
    run bash -c "bash '$PROJECT_ROOT/bin/video-tools' < /dev/null 2>&1"
    [ "$status" -eq 1 ]
    [[ "$output" == *"stdin is closed"* ]]
}

@test "tui: an invalid choice is reported and the menu continues" {
    run menu 'x\n0\n'
    [[ "$output" == *"Invalid choice"* ]]
    [[ "$output" == *"Thanks for using"* ]]
}

@test "tui: session entries open doctor, history and configuration" {
    run menu 'd\n\nh\n\nc\n0\n0\n'
    [[ "$output" == *"environment check"* ]]
    [[ "$output" == *"║  History"* ]]
    [[ "$output" == *"║  Configuration"* ]]
}

@test "tui: the batch queue can add a job from the menu" {
    run menu 'b\n1\ntrim\n-i clip.mp4 -s 0 -e 1\n0\n0\n'
    [[ "$output" == *"║  Batch Queue"* ]]
    [[ "$output" == *"Added to queue"* ]]
    run menu 'b\n1\nnot-a-command\n0\n0\n'
    [[ "$output" == *"Unknown command"* ]]
}

# -- editing a prompt must not eat the prompt (needs a real pseudo-terminal) -----------

# pty_keys <keystroke script...>: run the menu under util-linux script(1) and print what the
# terminal received. Skipped where script(1) is not the util-linux one (macOS has another).
pty_available() {
    command -v script >/dev/null && script --version 2>&1 | grep -q util-linux
}

erase_count() { printf '%s' "$1" | tr '\r' '\n' | grep -ao $'\010\033\[K' | wc -l; }

@test "tui: backspace in the main prompt erases only what was typed" {
    pty_available || skip "util-linux script(1) not available"
    raw=$( { sleep 1; printf '12'; sleep 0.3; printf '\177\177\177\177'; sleep 0.3; printf '0\r'; sleep 1; } \
        | TERM=xterm COLUMNS=80 script -qfc "bash '$PROJECT_ROOT/bin/video-tools'" /dev/null 2>&1 )
    # typed "12": exactly two characters can be erased, extra backspaces must do nothing
    [ "$(erase_count "$raw")" -eq 2 ]
    [[ "$raw" == *"Choice"* ]]
}

@test "tui: backspace in the path prompt keeps the prompt and erases only the typed text" {
    pty_available || skip "util-linux script(1) not available"
    num=$(printf '0\n' | COLUMNS=80 bash "$PROJECT_ROOT/bin/video-tools" 2>&1 | grep -oE '[0-9]+\)  Media Info' | grep -oE '^[0-9]+')
    raw=$( { sleep 1; printf '%s\r' "$num"; sleep 1; printf 'abc'; sleep 0.3; printf '\177\177\177\177\177'; sleep 0.3; printf '\r'; sleep 1; printf '\r'; sleep 1; printf '0\r'; sleep 1; } \
        | TERM=xterm COLUMNS=80 script -qfc "bash '$PROJECT_ROOT/bin/video-tools'" /dev/null 2>&1 )
    [ "$(erase_count "$raw")" -eq 3 ]
    [[ "$raw" == *"Path"* ]]
}

@test "modules: an old session with new modules says to restart instead of failing obscurely" {
    # simulates libraries loaded before an upgrade: the module is read fresh but VT_LIB_API is unknown
    run env -u VT_LIB_API VT_COMMON_LOADED=1 bash -c "source '$PROJECT_ROOT/modules/trim.sh'"
    [ "$status" -eq 1 ]
    [[ "$output" == *"updated while this session was open"* ]]
    [[ "$output" == *"restart"* ]]
}

# -- the configuration screen can change things ------------------------------------------

cfg_file() { printf '%s/video-tools/config' "$XDG_CONFIG_HOME"; }

# in_cfg <keystrokes>: open the menu, go to Configuration (c), type the keystrokes, leave and exit
in_cfg() {
    local keys="$1"
    shift
    menu "c\n${keys}0\n0\n" HOME="$BATS_TEST_TMPDIR/home" "$@"
}

@test "config screen: lists every setting with its default" {
    run in_cfg ''
    [[ "$output" == *"Output folder"*"next to each original"*"(default)"* ]]
    [[ "$output" == *"Parallel jobs"*"automatic"* ]]
    [[ "$output" == *"Default quality (CRF)"*"23"* ]]
    [[ "$output" == *"Prefer H.265"*"no"* ]]
    [[ "$output" == *"GPU encoding"*"auto  (default)"* ]]
    [[ "$output" == *"Reset everything"* ]]
}

@test "config screen: a number edits that setting, saves it and shows it right away" {
    run in_cfg '3\n30\n'
    [[ "$output" == *"Saved."* ]]
    grep -q 'VIDEO_TOOLS_CRF="30"' "$(cfg_file)"
    # the redrawn screen already shows the new value
    [[ "$output" == *"Default quality (CRF)"*"30"* ]]
    # and the command line sees it too
    run bash "$PROJECT_ROOT/bin/video-tools" --no-color config show
    [[ "$output" == *"crf:"*"30"* ]]
}

@test "config screen: invalid values are refused with a reason and nothing is saved" {
    run in_cfg '3\n99\n2\nabc\n'
    [[ "$output" == *"Not saved: use a whole number from 0 to 51."* ]]
    [[ "$output" == *"Not saved: use a whole number from 1 to 256."* ]]
    ! grep -q 'VIDEO_TOOLS_CRF="[0-9]' "$(cfg_file)" 2>/dev/null
    ! grep -q 'VIDEO_TOOLS_PARALLEL="[0-9]' "$(cfg_file)" 2>/dev/null
}

@test "config screen: Enter keeps the value and a dash restores the default" {
    in_cfg '3\n30\n' > /dev/null
    run in_cfg '3\n\n'
    [[ "$output" == *"Kept as it was."* ]]
    grep -q 'VIDEO_TOOLS_CRF="30"' "$(cfg_file)"
    run in_cfg '3\n-\n'
    [[ "$output" == *"Saved."* ]]
    grep -q 'VIDEO_TOOLS_CRF=""' "$(cfg_file)"
}

@test "config screen: output folder accepts ~ and parallel jobs a number" {
    run in_cfg '1\n~/out\n2\n4\n'
    grep -q "VIDEO_TOOLS_OUTPUT_DIR=\"$BATS_TEST_TMPDIR/home/out\"" "$(cfg_file)"
    grep -q 'VIDEO_TOOLS_PARALLEL="4"' "$(cfg_file)"
}

@test "config screen: H.265 preference is a pick-from-a-list question" {
    run in_cfg '4\n1\n'
    [[ "$output" == *"Prefer H.265 for compress?"* ]]
    grep -q 'VIDEO_TOOLS_H265="yes"' "$(cfg_file)"
    run in_cfg '4\n2\n'
    grep -q 'VIDEO_TOOLS_H265="no"' "$(cfg_file)"
}

@test "config screen: GPU encoding lists the options, auto and off can be saved" {
    run in_cfg '5\n2\n'
    [[ "$output" == *"use the GPU when one works"*"always encode on the CPU"* ]]
    grep -q 'VIDEO_TOOLS_HWACCEL="off"' "$(cfg_file)"
    run in_cfg '5\n1\n'
    grep -q 'VIDEO_TOOLS_HWACCEL="auto"' "$(cfg_file)"
}

@test "config screen: a GPU kind that does not work here is refused" {
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    mkdir -p "$BATS_TEST_TMPDIR/fake"
    printf '#!/bin/bash\ncase "$*" in *-encoders*) echo " V....D h264_nvenc NVIDIA";; *) exit 1;; esac\n' > "$BATS_TEST_TMPDIR/fake/ffmpeg"
    chmod +x "$BATS_TEST_TMPDIR/fake/ffmpeg"
    run in_cfg '5\n3\n' PATH="$BATS_TEST_TMPDIR/fake:$PATH"
    [[ "$output" == *"nvenc"*"does not work on this machine, so it was not saved."* ]]
    ! grep -q 'VIDEO_TOOLS_HWACCEL="nvenc"' "$(cfg_file)" 2>/dev/null
}

@test "config screen: an environment override is flagged and never written into the file" {
    run in_cfg '2\n4\n' VIDEO_TOOLS_CRF=18
    [[ "$output" == *"set by VIDEO_TOOLS_CRF in the environment"* ]]
    grep -q 'VIDEO_TOOLS_PARALLEL="4"' "$(cfg_file)"
    # saving the parallel setting must not freeze the temporary CRF override into the file
    ! grep -q 'VIDEO_TOOLS_CRF="18"' "$(cfg_file)"
}

@test "config screen: reset puts every setting back after a confirmation" {
    in_cfg '3\n30\n2\n4\n' > /dev/null
    run in_cfg 'r\nn\n'
    [[ "$output" == *"Nothing changed."* ]]
    grep -q 'VIDEO_TOOLS_CRF="30"' "$(cfg_file)"
    run in_cfg 'r\ny\n'
    [[ "$output" == *"back to the defaults"* ]]
    grep -q 'VIDEO_TOOLS_CRF=""' "$(cfg_file)"
    grep -q 'VIDEO_TOOLS_PARALLEL=""' "$(cfg_file)"
}

@test "config screen: an empty line or a wrong key just redraws" {
    run in_cfg '\nz\n'
    [[ "$output" == *"Pick 1 to 5, R or 0."* ]]
}

@test "config screen: a saved default shows up in the tools of the same session" {
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=64x64:r=5 -c:v libx264 -y "$BATS_TEST_TMPDIR/clip.mp4"
    num=$(printf '0\n' | COLUMNS=80 bash "$PROJECT_ROOT/bin/video-tools" 2>&1 | grep -oE '[0-9]+\)  Compress Video' | grep -oE '^[0-9]+')
    run menu "c\n3\n40\n0\n${num}\n$BATS_TEST_TMPDIR/clip.mp4\n\n\n\n0\n" HOME="$BATS_TEST_TMPDIR/home"
    [[ "$output" == *"CRF 40"* ]]
}

# -- the web page mirrors the real menu ---------------------------------------------------

@test "site: the module table follows the order of the real menu" {
    command -v node >/dev/null || skip "node not available"
    web=$(cd "$PROJECT_ROOT/html" && node -e "console.log(require('./scripts/build.js').menuLines().join('\n'))")
    # a narrow terminal prints one entry per line: "  12)  Remove Audio"
    real=$(printf '0\n' | COLUMNS=60 bash "$PROJECT_ROOT/bin/video-tools" 2>&1 \
        | grep -E '^ +[0-9]+\)  ' | grep -v ' 0)  ' | sed -E 's/^ *([0-9]+)\)  (.*[^ ]) *$/\1. \2/')
    [ -n "$web" ]
    [ "$web" = "$real" ]
}
