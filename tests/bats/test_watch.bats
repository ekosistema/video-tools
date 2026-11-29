# Regression: `watch` used to re-process its own output forever (the output lands in the
# watched folder and triggered another event). It must handle a new file exactly once.

setup() {
    load "helpers"
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    export XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/xdg"
    W="$BATS_TEST_TMPDIR/watched"
    LOG="$BATS_TEST_TMPDIR/watch.log"
    mkdir -p "$W"
    ffmpeg -v error -f lavfi -i testsrc=d=2:s=64x64:r=10 -c:v libx264 -y "$BATS_TEST_TMPDIR/clip.mp4"
}

teardown() {
    [ -n "$WATCH_PID" ] && kill "$WATCH_PID" 2>/dev/null
    pkill -f "inotifywait.*$BATS_TEST_TMPDIR" 2>/dev/null || true
    pkill -f "video-tools.*watch.*$BATS_TEST_TMPDIR" 2>/dev/null || true
}

@test "watch: a new file is processed once and its output does not retrigger" {
    "$PROJECT_ROOT/bin/video-tools" --no-color watch trim -i "$W" -s 0 -e 1 > "$LOG" 2>&1 &
    WATCH_PID=$!
    sleep 3
    cp "$BATS_TEST_TMPDIR/clip.mp4" "$W/new.mp4"
    sleep 10

    [ "$(grep -c 'New file detected' "$LOG")" -eq 1 ]
    [ "$(ls "$W" | grep -c '_trimmed_')" -eq 1 ]

    # Give a looping watcher time to show itself before asserting again
    sleep 5
    [ "$(grep -c 'New file detected' "$LOG")" -eq 1 ]
    [ "$(ls "$W" | grep -c '_trimmed_')" -eq 1 ]
}

@test "watch: files already in the folder are ignored, later files are picked up" {
    cp "$BATS_TEST_TMPDIR/clip.mp4" "$W/old.mp4"
    "$PROJECT_ROOT/bin/video-tools" --no-color watch trim -i "$W" -s 0 -e 1 > "$LOG" 2>&1 &
    WATCH_PID=$!
    sleep 3
    cp "$BATS_TEST_TMPDIR/clip.mp4" "$W/later.mp4"
    sleep 10

    [ "$(grep -c 'New file detected' "$LOG")" -eq 1 ]
    grep -q 'later.mp4' "$LOG"
    ! grep -q 'old.mp4' "$LOG"
}

@test "watch: an unknown command is rejected immediately" {
    run timeout 5 "$PROJECT_ROOT/bin/video-tools" --no-color watch nonsense -i "$W"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Unknown command for watch"* ]]
}
