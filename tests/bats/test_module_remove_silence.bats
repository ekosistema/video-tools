# Integration tests for `video-tools remove-silence` (real ffmpeg runs on generated clips).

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

@test "remove-silence: cuts the silent middle and shortens the video" {
    run vt remove-silence -i "$D/in.mp4" -o "$D/tight.mp4"
    [ "$status" -eq 0 ]
    awk -v d="$(duration "$D/tight.mp4")" 'BEGIN { exit !(d > 3.8 && d < 4.8) }'
    ffprobe -v error -show_entries stream=codec_type -of csv=p=0 "$D/tight.mp4" | grep -q audio
}

@test "remove-silence: nothing to cut is reported, not treated as an error" {
    ffmpeg -v error -f lavfi -i testsrc=d=2:s=64x64:r=5 -f lavfi -i sine=d=2 -shortest -c:v libx264 -c:a aac -y "$D/tone.mp4"
    run vt remove-silence -i "$D/tone.mp4" -o "$D/same.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" == *"No silence found"* ]]
    [ ! -e "$D/same.mp4" ]
}

@test "remove-silence: validates its numeric options" {
    run vt remove-silence -i "$D/in.mp4" --threshold 5
    [ "$status" -eq 1 ]
    run vt remove-silence -i "$D/in.mp4" --min-silence 0
    [ "$status" -eq 1 ]
}

