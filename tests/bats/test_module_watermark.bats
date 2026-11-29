# Integration tests for `video-tools watermark` (real ffmpeg runs on generated clips).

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

@test "watermark: overlays an image and keeps the video size and audio" {
    ffmpeg -v error -f lavfi -i color=c=red:s=64x64:d=1 -frames:v 1 -y "$D/logo.png"
    run vt watermark -i "$D/in.mp4" -w "$D/logo.png" --position tr --opacity 0.5 -o "$D/wm.mp4"
    [ "$status" -eq 0 ]
    [ "$(dims "$D/wm.mp4")" = "320,240" ]
    ffprobe -v error -show_entries stream=codec_type -of csv=p=0 "$D/wm.mp4" | grep -q audio
}

@test "watermark: validates image, position and opacity" {
    run vt watermark -i "$D/in.mp4"
    [ "$status" -eq 1 ]
    run vt watermark -i "$D/in.mp4" -w "$D/missing.png"
    [ "$status" -eq 1 ]
    echo x > "$D/fake.png"
    run vt watermark -i "$D/in.mp4" -w "$D/fake.png" --position middle
    [ "$status" -eq 1 ]
    run vt watermark -i "$D/in.mp4" -w "$D/fake.png" --opacity 3
    [ "$status" -eq 1 ]
}


@test "watermark: opacity below 0.1 is rejected as documented" {
    echo x > "$D/fake.png"
    run vt watermark -i "$D/in.mp4" -w "$D/fake.png" --opacity 0.05
    [ "$status" -eq 1 ]
    run vt watermark -i "$D/in.mp4" -w "$D/fake.png" --opacity 0.01
    [ "$status" -eq 1 ]
}
