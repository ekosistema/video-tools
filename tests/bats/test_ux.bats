# User-experience features: summaries, hints, overwrite policy, doctor, history, presets.

setup() {
    load "helpers"
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    export XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/xdg"
    unset VIDEO_TOOLS_OUTPUT_DIR VIDEO_TOOLS_CRF VIDEO_TOOLS_H265 VIDEO_TOOLS_PARALLEL VT_FORCE
    D="$BATS_TEST_TMPDIR/media"
    mkdir -p "$D"
    ffmpeg -v error -f lavfi -i testsrc=d=3:s=320x240:r=10 -f lavfi -i sine=d=3 -shortest \
        -c:v libx264 -g 10 -c:a aac -y "$D/in.mp4"
}

vt() { "$PROJECT_ROOT/bin/video-tools" --no-color "$@"; }

duration() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1"; }

@test "summary: success line shows size, change versus input and elapsed time" {
    run vt compress -i "$D/in.mp4" -q 35 -o "$D/out.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" =~ Created:.*\((.*B),\ [+-][0-9]+%\ vs\ .*B ]]
}

@test "summary: --json carries size_in, size_out and seconds" {
    run vt --json compress -i "$D/in.mp4" -q 35 -o "$D/out.mp4"
    [ "$status" -eq 0 ]
    line=$(printf '%s\n' "$output" | grep '"status":"ok"')
    [[ "$line" == *'"size_in":"'* ]]
    [[ "$line" == *'"size_out":"'* ]]
    [[ "$line" == *'"seconds":"'* ]]
}

@test "hints: a corrupt input produces an actionable suggestion" {
    echo "not a video" > "$D/bad.mp4"
    run vt compress -i "$D/bad.mp4" -o "$D/out.mp4"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Hint:"* ]]
    [[ "$output" == *"valid or complete media file"* ]]
}

@test "overwrite: an existing output is refused without --force" {
    echo "precious" > "$D/out.mp4"
    run vt trim -i "$D/in.mp4" -s 0 -e 1 -o "$D/out.mp4"
    [ "$status" -eq 1 ]
    [[ "$output" == *"--force"* ]]
    [ "$(cat "$D/out.mp4")" = "precious" ]
}

@test "overwrite: --force replaces the existing output" {
    echo "precious" > "$D/out.mp4"
    run vt --force trim -i "$D/in.mp4" -s 0 -e 1 -o "$D/out.mp4"
    [ "$status" -eq 0 ]
    [ "$(cat "$D/out.mp4")" != "precious" ]
    [ -s "$D/out.mp4" ]
}

@test "flags: --out-dir sends default-named outputs to that directory" {
    mkdir "$D/elsewhere"
    run vt --out-dir "$D/elsewhere" trim -i "$D/in.mp4" -s 0 -e 1
    [ "$status" -eq 0 ]
    [ "$(ls "$D/elsewhere" | grep -c _trimmed_)" -eq 1 ]
}

@test "flags: --input and --output work as aliases in every module" {
    run vt trim --input "$D/in.mp4" --output "$D/a.mp4" -s 0 -e 1
    [ "$status" -eq 0 ]
    [ -s "$D/a.mp4" ]
    run vt trim --input="$D/in.mp4" --output="$D/b.mp4" -s 0 -e 1
    [ "$status" -eq 0 ]
    [ -s "$D/b.mp4" ]
}

@test "flags: --parallel requires a number" {
    run vt --parallel abc trim -i "$D/in.mp4" -s 0
    [ "$status" -eq 2 ]
}

@test "flags: --quiet hides info and success messages but not errors" {
    run vt --quiet trim -i "$D/in.mp4" -s 0 -e 1 -o "$D/q.mp4"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    echo "x" > "$D/bad.mp4"
    run vt --quiet compress -i "$D/bad.mp4" -o "$D/q2.mp4"
    [ "$status" -eq 1 ]
    [[ "$output" == *"ERR"* ]]
}

@test "color: no escape sequences when output is not a terminal" {
    run "$PROJECT_ROOT/bin/video-tools" trim -i "$D/in.mp4" -s 0 -e 1 -o "$D/c.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" != *$'\033'* ]]
}

@test "color: NO_COLOR is honoured" {
    NO_COLOR=1 run "$PROJECT_ROOT/bin/video-tools" --help
    [[ "$output" != *$'\033'* ]]
}

@test "time units: 1s and 2s style values are accepted by trim" {
    run vt trim -i "$D/in.mp4" -s 1s -e 2s -o "$D/t.mp4"
    [ "$status" -eq 0 ]
    awk -v d="$(duration "$D/t.mp4")" 'BEGIN { exit !(d > 0.5 && d < 1.6) }'
}

@test "time units: 1m30s is converted to seconds before reaching ffmpeg" {
    run vt --dry-run trim -i "$D/in.mp4" -s 1m30s -e 2m
    [ "$status" -eq 0 ]
    [[ "$output" == *"-ss 90"* ]]
    [[ "$output" == *"-to 120"* ]]
}

@test "size units: K, M and G target sizes are accepted, garbage is not" {
    run vt --dry-run compress -i "$D/in.mp4" --target-size 500K
    [ "$status" -eq 0 ]
    run vt --dry-run compress -i "$D/in.mp4" --target-size 1.5G
    [ "$status" -eq 0 ]
    run vt --dry-run compress -i "$D/in.mp4" --target-size 5X
    [ "$status" -eq 1 ]
}

@test "doctor: checks the environment and exits 0 when everything required exists" {
    run vt doctor
    [ "$status" -eq 0 ]
    [[ "$output" == *"ffmpeg"* ]]
    [[ "$output" == *"encoder libx264"* ]]
    [[ "$output" == *"Everything required is in place"* ]]
}

@test "history: entries are replayable with --rerun" {
    run vt trim -i "$D/in.mp4" -s 0 -e 1
    [ "$status" -eq 0 ]
    run vt history
    [[ "$output" == *"trim -i $D/in.mp4 -s 0 -e 1"* ]]
    [[ "$output" == *"--rerun"* ]]
    run vt history --rerun 1
    [ "$status" -eq 0 ]
    [[ "$output" == *"Re-running"* ]]
}

@test "history: dry runs are not recorded and --clear empties it" {
    run vt --dry-run trim -i "$D/in.mp4" -s 0 -e 1
    run vt history
    [[ "$output" == *"No history yet"* ]]
    vt trim -i "$D/in.mp4" -s 0 -e 1 > /dev/null
    run vt history --clear
    [ "$status" -eq 0 ]
    run vt history
    [[ "$output" == *"No history yet"* ]]
}

@test "history: re-running an unknown entry fails cleanly" {
    run vt history --rerun 99
    [ "$status" -eq 1 ]
}

@test "preset run: saved flags are applied to a new command" {
    run vt preset save first-second -s 0 -e 1
    [ "$status" -eq 0 ]
    run vt preset run first-second trim -i "$D/in.mp4" -o "$D/p.mp4"
    [ "$status" -eq 0 ]
    awk -v d="$(duration "$D/p.mp4")" 'BEGIN { exit !(d > 0.5 && d < 1.6) }'
}

@test "preset run: unknown preset fails and creates nothing" {
    run vt preset run nope trim -i "$D/in.mp4" -o "$D/p.mp4"
    [ "$status" -ne 0 ]
    [ ! -e "$D/p.mp4" ]
}

# -- review fixes ----------------------------------------------------------------

@test "overwrite: a FORCE variable in the environment does not disable the protection" {
    echo "precious" > "$D/out.mp4"
    FORCE=1 run vt trim -i "$D/in.mp4" -s 0 -e 1 -o "$D/out.mp4"
    [ "$status" -eq 1 ]
    [ "$(cat "$D/out.mp4")" = "precious" ]
    VT_FORCE=1 run vt trim -i "$D/in.mp4" -s 0 -e 1 -o "$D/out.mp4"
    [ "$status" -eq 1 ]
}

@test "history: global flags are stored so a replay repeats the run as it was" {
    run vt --force trim -i "$D/in.mp4" -s 0 -e 1 -o "$D/out.mp4"
    [ "$status" -eq 0 ]
    run vt history
    [[ "$output" == *"--force trim -i $D/in.mp4"* ]]
    # the output exists now: only a faithful replay (with --force) succeeds
    run vt history --rerun 1
    [ "$status" -eq 0 ]
}

@test "history: --out-dir is replayed too" {
    mkdir "$D/out"
    run vt --out-dir "$D/out" trim -i "$D/in.mp4" -s 0 -e 1
    [ "$status" -eq 0 ]
    run vt history
    [[ "$output" == *"--out-dir $D/out trim"* ]]
    run vt history --rerun 1
    [ "$status" -eq 0 ]
    [ "$(ls "$D/out" | grep -c _trimmed_)" -eq 2 ]
}

@test "config: a value can be cleared with an empty string or unset" {
    run vt config set crf 28
    [ "$status" -eq 0 ]
    run vt config show
    [[ "$output" == *"crf:"*"28"* ]]
    run vt config set crf ""
    [ "$status" -eq 0 ]
    run vt config show
    [[ "$output" == *"(23)"* ]]
    vt config set output-dir /tmp/somewhere > /dev/null
    run vt config unset output-dir
    [ "$status" -eq 0 ]
    run vt config show
    [[ "$output" == *"(current dir)"* ]]
}

@test "config: set without a value still prints usage" {
    run vt config set crf
    [ "$status" -eq 1 ]
    [[ "$output" == *"Usage"* ]]
}

@test "pipe: stdout carries only the output path, so commands really chain" {
    run bash -c "bash '$PROJECT_ROOT/bin/video-tools' --no-color --pipe trim -i '$D/in.mp4' -s 0 -e 1 -o '$D/a.mp4' 2>/dev/null"
    [ "$status" -eq 0 ]
    [ "$output" = "$D/a.mp4" ]
    run bash -c "bash '$PROJECT_ROOT/bin/video-tools' --no-color --pipe trim -i '$D/in.mp4' -s 0 -e 2 -o '$D/c.mp4' 2>/dev/null \
        | bash '$PROJECT_ROOT/bin/video-tools' --no-color --pipe compress -q 35 -o '$D/d.mp4' 2>/dev/null"
    [ "$status" -eq 0 ]
    [ "$output" = "$D/d.mp4" ]
    [ -s "$D/d.mp4" ]
}
