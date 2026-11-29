# Integration tests for `video-tools normalize-audio` (real ffmpeg runs on generated clips).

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

@test "normalize-audio: brings loudness close to the target and keeps the video" {
    has_filter loudnorm || skip "no loudnorm"
    run vt normalize-audio -i "$D/in.mp4" --target -20 -o "$D/norm.mp4"
    [ "$status" -eq 0 ]
    measured=$(ffmpeg -nostdin -hide_banner -i "$D/norm.mp4" -vn -af loudnorm=print_format=summary -f null - 2>&1 \
        | sed -n 's/^Input Integrated: *\(-\{0,1\}[0-9.]*\) LUFS.*/\1/p')
    awk -v m="$measured" 'BEGIN { exit !(m > -21.5 && m < -18.5) }'
    [ "$(dims "$D/norm.mp4")" = "320,240" ]
}

@test "normalize-audio: validates ranges and requires an audio track" {
    run vt normalize-audio -i "$D/in.mp4" --target 5
    [ "$status" -eq 1 ]
    run vt normalize-audio -i "$D/in.mp4" --lra abc
    [ "$status" -eq 1 ]
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=64x64:r=5 -c:v libx264 -y "$D/mute.mp4"
    run vt normalize-audio -i "$D/mute.mp4"
    [ "$status" -eq 1 ]
    [[ "$output" == *"no audio"* ]]
}

