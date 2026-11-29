# Integration tests: real ffmpeg runs on generated clips (skipped without ffmpeg).

setup() {
    load "helpers"
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    export XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/xdg"
    unset VIDEO_TOOLS_OUTPUT_DIR VIDEO_TOOLS_CRF VIDEO_TOOLS_H265 VIDEO_TOOLS_PARALLEL
    D="$BATS_TEST_TMPDIR/media"
    mkdir -p "$D"
    make_clip "$D/in.mp4"
}

# make_clip <path>: 3 s video + audio, one keyframe per second (needed to split with -c copy)
make_clip() {
    ffmpeg -v error -f lavfi -i testsrc=d=3:s=320x240:r=10 -f lavfi -i sine=d=3 -shortest \
        -c:v libx264 -g 10 -c:a aac -y "$1"
}

vt() { "$PROJECT_ROOT/bin/video-tools" --no-color "$@"; }

duration() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1"; }

@test "integration: every module produces a valid output" {
    ffmpeg -v error -i "$D/in.mp4" -c copy -y "$D/in.mov"

    vt crop -i "$D/in.mp4" -w 100 -h 80 -o "$D/crop.mp4"
    vt resize -i "$D/in.mp4" -w 160 -o "$D/resize.mp4"
    vt speed -i "$D/in.mp4" -f 2 -o "$D/speed.mp4"
    vt compress -i "$D/in.mp4" -q 30 -o "$D/compress.mp4"
    vt compress -i "$D/in.mp4" -q 30 --h265 -o "$D/h265.mp4"
    vt trim -i "$D/in.mp4" -s 0 -e 2 -o "$D/trim.mp4"
    vt thumbnail -i "$D/in.mp4" -t 1 -o "$D/thumb.jpg"
    vt extract-audio -i "$D/in.mp4" -o "$D/audio.wav"
    vt remove-audio -i "$D/in.mp4" -o "$D/noaudio.mp4"
    vt convert-prores -i "$D/in.mov" -o "$D/prores.mp4"
    vt randomize -i "$D/in.mp4" -o "$D/random.mp4"
    vt merge -i "$D/in.mp4" -i "$D/in.mp4" -o "$D/merged.mp4"

    for f in crop.mp4 resize.mp4 speed.mp4 compress.mp4 h265.mp4 trim.mp4 thumb.jpg audio.wav noaudio.mp4 prores.mp4 random.mp4 merged.mp4; do
        [ -s "$D/$f" ] || { echo "missing output: $f"; false; }
    done
    # remove-audio really drops the audio track, merge doubles the length
    ! ffprobe -v error -show_entries stream=codec_type -of csv=p=0 "$D/noaudio.mp4" | grep -q audio
    awk -v d="$(duration "$D/merged.mp4")" 'BEGIN { exit !(d > 5.5 && d < 6.5) }'
}

@test "integration: split and multi-thumbnail write into their own folders" {
    run vt split -i "$D/in.mp4" -t 1
    [ "$status" -eq 0 ]
    [ "$(ls "$D/in_clips" | wc -l)" -ge 2 ]
    run vt thumbnail -i "$D/in.mp4" --count 2
    [ "$status" -eq 0 ]
    [ "$(ls "$D/in_thumbnails" | wc -l)" -eq 2 ]
}

@test "integration: stabilize works when ffmpeg has vidstab" {
    ffmpeg -hide_banner -filters 2>/dev/null | grep -q vidstabdetect || skip "ffmpeg built without libvidstab"
    run vt stabilize -i "$D/in.mp4" -o "$D/stab.mp4"
    [ "$status" -eq 0 ]
    [ -s "$D/stab.mp4" ]
}

@test "dry-run: prints the ffmpeg command and creates nothing" {
    run vt --dry-run trim -i "$D/in.mp4" -s 0 -e 1 -o "$D/dry.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Dry run: ffmpeg"* ]]
    [[ "$output" == *"Would create"* ]]
    [ ! -e "$D/dry.mp4" ]
    [ ! -e "$D/dry.vt-part.mp4" ]
}

@test "dry-run: split and multi-thumbnail do not create directories" {
    run vt --dry-run split -i "$D/in.mp4" -t 1
    [ "$status" -eq 0 ]
    [ ! -d "$D/in_clips" ]
    run vt --dry-run thumbnail -i "$D/in.mp4" --count 2
    [ ! -d "$D/in_thumbnails" ]
}

@test "atomic output: a failed run leaves neither output nor temp file" {
    echo "not a video" > "$D/bad.mp4"
    run vt compress -i "$D/bad.mp4" -o "$D/bad_out.mp4"
    [ "$status" -eq 1 ]
    [ ! -e "$D/bad_out.mp4" ]
    [ ! -e "$D/bad_out.vt-part.mp4" ]
    [[ "$output" == *"ffmpeg:"* ]]    # the ffmpeg error is shown, not swallowed
}

@test "atomic output: an existing file is untouched when the new run fails" {
    echo "precious" > "$D/keep.mp4"
    run vt trim -i "$D/bad_input_does_not_exist.mp4" -s 0 -e 1 -o "$D/keep.mp4"
    [ "$status" -eq 1 ]
    [ "$(cat "$D/keep.mp4")" = "precious" ]
}

@test "folder mode: handles upper-case extensions and ignores non-video files" {
    mkdir "$D/folder"
    cp "$D/in.mp4" "$D/folder/a.MP4"
    cp "$D/in.mp4" "$D/folder/b.mp4"
    echo "text" > "$D/folder/notes.txt"
    run vt trim -i "$D/folder" -s 0 -e 1
    [ "$status" -eq 0 ]
    [ "$(ls "$D/folder" | grep -c _trimmed_)" -eq 2 ]
}

@test "folder mode: --parallel processes every file and reports success" {
    mkdir "$D/folder"
    for n in a b c d; do cp "$D/in.mp4" "$D/folder/$n.mp4"; done
    run vt --parallel 3 trim -i "$D/folder" -s 0 -e 1
    [ "$status" -eq 0 ]
    [ "$(ls "$D/folder" | grep -c _trimmed_)" -eq 4 ]
}

@test "folder mode: one bad file makes the exit code non-zero but the rest are processed" {
    mkdir "$D/folder"
    cp "$D/in.mp4" "$D/folder/good.mp4"
    echo "broken" > "$D/folder/bad.mp4"
    run vt compress -i "$D/folder" -q 35
    [ "$status" -eq 1 ]
    [ "$(ls "$D/folder" | grep -c 'good_compressed_')" -eq 1 ]
}

@test "config: output-dir sends default-named outputs to that directory" {
    mkdir "$D/out"
    VIDEO_TOOLS_OUTPUT_DIR="$D/out" run vt trim -i "$D/in.mp4" -s 0 -e 1
    [ "$status" -eq 0 ]
    [ "$(ls "$D/out" | grep -c _trimmed_)" -eq 1 ]
}

@test "config: default crf and prefer-h265 are applied by compress" {
    VIDEO_TOOLS_CRF=33 VIDEO_TOOLS_H265=yes run vt --dry-run compress -i "$D/in.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" == *"-crf 33"* ]]
    [[ "$output" == *"libx265"* ]]
    VIDEO_TOOLS_H265=yes run vt --dry-run compress -i "$D/in.mp4" --no-h265
    [[ "$output" == *"libx264"* ]]
}

@test "history: successful operations are recorded" {
    run vt trim -i "$D/in.mp4" -s 0 -e 1 -o "$D/h.mp4"
    [ "$status" -eq 0 ]
    run vt history
    [[ "$output" == *"trim -i"* ]]
    [[ "$output" == *"h.mp4"* ]]
}

@test "json: output with quotes and backslashes in the path stays valid JSON" {
    cp "$D/in.mp4" "$D/we\"ird.mp4"
    run vt --json trim -i "$D/we\"ird.mp4" -s 0 -e 1 -o "$D/o.mp4"
    [ "$status" -eq 0 ]
    line=$(printf '%s\n' "$output" | grep '"status":"ok"')
    [[ "$line" == *'we\"ird.mp4'* ]]
}

@test "progress: bar reaches 100% when forced on a non-terminal" {
    VIDEO_TOOLS_PROGRESS=1 run vt trim -i "$D/in.mp4" -s 0 -e 2 -o "$D/p.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" == *"100%"* ]]
}

@test "startup: module discovery lists every module" {
    run vt --help
    for c in compress convert-prores crop extract-audio merge randomize remove-audio resize speed split stabilize thumbnail trim; do
        [[ "$output" == *"$c"* ]] || { echo "missing $c"; false; }
    done
}
