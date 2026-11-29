setup() {
    load "helpers"
    TEST_TEMP="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

@test "exit codes: missing file returns 1" {
    run "$PROJECT_ROOT/bin/video-tools" trim -i "$TEST_TEMP/no-existe.mp4" -s 1
    [ "$status" -eq 1 ]
}

@test "exit codes: compress on a corrupt file returns 1" {
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    echo "no soy un video" > "$TEST_TEMP/bad.mp4"
    run "$PROJECT_ROOT/bin/video-tools" compress -i "$TEST_TEMP/bad.mp4" -o "$TEST_TEMP/out.mp4"
    [ "$status" -eq 1 ]
}

@test "exit codes: successful compress returns 0 and creates the file" {
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    ffmpeg -v error -f lavfi -i testsrc=d=2:s=160x120:r=10 -c:v libx264 -y "$TEST_TEMP/in.mp4"
    run "$PROJECT_ROOT/bin/video-tools" compress -i "$TEST_TEMP/in.mp4" -o "$TEST_TEMP/out.mp4"
    [ "$status" -eq 0 ]
    [ -s "$TEST_TEMP/out.mp4" ]
}

@test "exit codes: a failure in a folder run is not lost (vt_fail/vt_status)" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        vt_status || exit 9
        vt_fail
        vt_status && exit 8
        exit 0
    "
    [ "$status" -eq 0 ]
}

@test "progress: trim with progress bar succeeds and reaches 100%" {
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    ffmpeg -v error -f lavfi -i testsrc=d=3:s=160x120:r=10 -c:v libx264 -y "$TEST_TEMP/in.mp4"
    VIDEO_TOOLS_PROGRESS=1 run "$PROJECT_ROOT/bin/video-tools" trim -i "$TEST_TEMP/in.mp4" -s 0 -e 2 -o "$TEST_TEMP/out.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" == *"100%"* ]]
    [ -s "$TEST_TEMP/out.mp4" ]
}

@test "merge: names with an apostrophe are escaped in the concat list" {
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    d="$(cygpath -m "$TEST_TEMP" 2>/dev/null || echo "$TEST_TEMP")"
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=160x120:r=10 -c:v libx264 -y "$d/it's.mp4"
    cp "$d/it's.mp4" "$d/b.mp4"
    run "$PROJECT_ROOT/bin/video-tools" merge -i "$d/it's.mp4" -i "$d/b.mp4" -o "$d/m.mp4"
    [ "$status" -eq 0 ]
    [ -s "$d/m.mp4" ]
}

@test "resize: a single dimension keeps the aspect ratio" {
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=320x240:r=10 -c:v libx264 -y "$TEST_TEMP/in.mp4"
    run "$PROJECT_ROOT/bin/video-tools" resize -i "$TEST_TEMP/in.mp4" -w 160 -o "$TEST_TEMP/out.mp4"
    [ "$status" -eq 0 ]
    dims=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$TEST_TEMP/out.mp4")
    [ "$dims" = "160,120" ]
}
