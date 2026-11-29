# Integration tests for `video-tools gif` (real ffmpeg runs on generated clips).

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

@test "gif: creates a real GIF from a segment" {
    run vt gif -i "$D/in.mp4" -s 1 -e 3 --fps 8 --width 120 -o "$D/a.gif"
    [ "$status" -eq 0 ]
    [ "$(head -c 3 "$D/a.gif")" = "GIF" ]
    [ "$(dims "$D/a.gif")" = "120,90" ]
}

@test "gif: webp output works when ffmpeg has libwebp" {
    has_encoder libwebp || skip "no libwebp"
    run vt gif -i "$D/in.mp4" --format webp --width 120 -o "$D/a.webp"
    [ "$status" -eq 0 ]
    [ "$(head -c 4 "$D/a.webp")" = "RIFF" ]
}

@test "gif: rejects bad fps, format and time order" {
    run vt gif -i "$D/in.mp4" --fps 0
    [ "$status" -eq 1 ]
    run vt gif -i "$D/in.mp4" --format mov
    [ "$status" -eq 1 ]
    run vt gif -i "$D/in.mp4" -s 5 -e 2
    [ "$status" -eq 1 ]
}

