# Integration tests for `video-tools subtitles` (real ffmpeg runs on generated clips).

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

@test "subtitles: adds a selectable track without re-encoding the video" {
    printf '1\n00:00:00,000 --> 00:00:02,000\nHello\n' > "$D/s.srt"
    run vt subtitles -i "$D/in.mp4" -s "$D/s.srt" --lang spa -o "$D/soft.mp4"
    [ "$status" -eq 0 ]
    ffprobe -v error -show_entries stream=codec_type -of csv=p=0 "$D/soft.mp4" | grep -q subtitle
    [ "$(ffprobe -v error -select_streams s:0 -show_entries stream_tags=language -of csv=p=0 "$D/soft.mp4")" = "spa" ]
}

@test "subtitles: --burn works when ffmpeg has libass" {
    has_filter subtitles || skip "no libass"
    printf '1\n00:00:00,000 --> 00:00:02,000\nHello\n' > "$D/s.srt"
    run vt subtitles -i "$D/in.mp4" -s "$D/s.srt" --burn -o "$D/hard.mp4"
    [ "$status" -eq 0 ]
    ! ffprobe -v error -show_entries stream=codec_type -of csv=p=0 "$D/hard.mp4" | grep -q subtitle
}

@test "subtitles: a name with quotes and commas does not break --burn" {
    has_filter subtitles || skip "no libass"
    printf '1\n00:00:00,000 --> 00:00:02,000\nHello\n' > "$D/it's, a sub.srt"
    run vt subtitles -i "$D/in.mp4" -s "$D/it's, a sub.srt" --burn -o "$D/hard2.mp4"
    [ "$status" -eq 0 ]
}

@test "subtitles: validates file, extension and language" {
    run vt subtitles -i "$D/in.mp4"
    [ "$status" -eq 1 ]
    echo x > "$D/s.txt"
    run vt subtitles -i "$D/in.mp4" -s "$D/s.txt"
    [ "$status" -eq 1 ]
    printf '1\n00:00:00,000 --> 00:00:01,000\nHi\n' > "$D/s.srt"
    run vt subtitles -i "$D/in.mp4" -s "$D/s.srt" --lang "e;n"
    [ "$status" -eq 1 ]
}

