# Integration tests for `video-tools info` (real ffmpeg runs on generated clips).

setup() {
    load "helpers"
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    export XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/xdg"
    unset VIDEO_TOOLS_OUTPUT_DIR VIDEO_TOOLS_CRF VIDEO_TOOLS_H265 VIDEO_TOOLS_PARALLEL VT_FORCE VT_RECURSIVE
    D="$BATS_TEST_TMPDIR/media"
    mkdir -p "$D"
    # 6 s: 2 s tone, 2 s silence, 2 s tone; keyframe every second
    ffmpeg -v error -f lavfi -i testsrc=d=6:s=320x240:r=10 \
        -f lavfi -i "sine=d=2:f=440" -f lavfi -i "anullsrc=d=2:r=44100:cl=mono" -f lavfi -i "sine=d=2:f=880" \
        -filter_complex "[1][2][3]concat=n=3:v=0:a=1,aresample=44100[a]" -map 0:v -map "[a]" \
        -c:v libx264 -g 10 -c:a aac -y "$D/in.mp4"
}

vt() { "$PROJECT_ROOT/bin/video-tools" --no-color "$@"; }
duration() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1"; }
dims() { ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$1"; }
has_filter() { ffmpeg -hide_banner -filters 2>/dev/null | grep -q " $1 "; }
has_encoder() { ffmpeg -hide_banner -encoders 2>/dev/null | grep -q " $1 "; }

@test "info: prints codec, resolution, frame rate and audio" {
    run vt info -i "$D/in.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" == *"h264 320x240 @ 10.00 fps"* ]]
    [[ "$output" == *"aac"* ]]
    [[ "$output" == *"00:00:06"* ]]
}

@test "info: --json gives one parseable object with the key fields" {
    run vt --json info -i "$D/in.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" == *'"module":"info"'* ]]
    [[ "$output" == *'"width":"320"'* ]]
    [[ "$output" == *'"video_codec":"h264"'* ]]
}

@test "info: a file that is not media fails with exit 1" {
    echo "text" > "$D/bad.mp4"
    run vt info -i "$D/bad.mp4"
    [ "$status" -eq 1 ]
}

