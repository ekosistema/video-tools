# Options of existing commands: merge/trim --reencode, compress --profile, split --by-size/--scenes, -r, doctor.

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

# -- merge --reencode ---------------------------------------------------------------

@test "merge: inputs with different sizes are refused with a --reencode hint" {
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=160x120:r=10 -f lavfi -i sine=d=1 -shortest -c:v libx264 -c:a aac -y "$D/small.mp4"
    run vt merge -i "$D/in.mp4" -i "$D/small.mp4" -o "$D/m.mp4"
    [ "$status" -eq 1 ]
    [[ "$output" == *"--reencode"* ]]
    [ ! -e "$D/m.mp4" ]
}

@test "merge: --reencode merges different sizes and frame rates into one clean file" {
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=160x120:r=25 -f lavfi -i sine=d=1 -shortest -c:v libx264 -c:a aac -y "$D/small.mp4"
    run vt merge -i "$D/in.mp4" -i "$D/small.mp4" --reencode -o "$D/m.mp4"
    [ "$status" -eq 0 ]
    [ "$(dims "$D/m.mp4")" = "320,240" ]
    awk -v d="$(duration "$D/m.mp4")" 'BEGIN { exit !(d > 6.5 && d < 7.6) }'
}

# -- trim --reencode ----------------------------------------------------------------

@test "trim: --reencode cuts at the requested time even between keyframes" {
    run vt trim -i "$D/in.mp4" -s 0.5 -e 2.5 --reencode -o "$D/exact.mp4"
    [ "$status" -eq 0 ]
    awk -v d="$(duration "$D/exact.mp4")" 'BEGIN { exit !(d > 1.8 && d < 2.3) }'
}

# -- compress --profile --------------------------------------------------------------

@test "compress: profiles set sensible defaults and explicit flags win" {
    run vt --dry-run compress -i "$D/in.mp4" --profile web
    [ "$status" -eq 0 ]
    [[ "$output" == *"-crf 26"* ]]
    [[ "$output" == *"720"* ]]
    run vt --dry-run compress -i "$D/in.mp4" --profile archive
    [[ "$output" == *"libx265"* ]]
    run vt --dry-run compress -i "$D/in.mp4" --profile web -q 30
    [[ "$output" == *"-crf 30"* ]]
    run vt --dry-run compress -i "$D/in.mp4" --profile whatsapp
    [[ "$output" == *"-b:v"* ]]
}

@test "compress: an unknown profile is rejected" {
    run vt compress -i "$D/in.mp4" --profile cinema
    [ "$status" -eq 1 ]
}

@test "compress: --profile web scales big videos down to 720p" {
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=1280x960:r=10 -c:v libx264 -y "$D/big.mp4"
    run vt compress -i "$D/big.mp4" --profile web -o "$D/web.mp4"
    [ "$status" -eq 0 ]
    [ "$(dims "$D/web.mp4")" = "960,720" ]
}

# -- split --by-size / --scenes ------------------------------------------------------

@test "split: --by-size creates several parts for a small size limit" {
    run vt split -i "$D/in.mp4" --by-size 20K
    [ "$status" -eq 0 ]
    [ "$(ls "$D/in_clips" | wc -l)" -ge 2 ]
}

@test "split: --scenes cuts at hard scene changes" {
    ffmpeg -v error -f lavfi -i color=c=red:s=160x120:d=1:r=10 -f lavfi -i color=c=blue:s=160x120:d=1:r=10 \
        -f lavfi -i color=c=green:s=160x120:d=1:r=10 -filter_complex "concat=n=3:v=1:a=0" \
        -c:v libx264 -g 5 -y "$D/scenes.mp4"
    run vt split -i "$D/scenes.mp4" --scenes
    [ "$status" -eq 0 ]
    [ "$(ls "$D/scenes_clips" | wc -l)" -eq 3 ]
}

@test "split: --scenes and --by-size cannot be combined, bad values are rejected" {
    run vt split -i "$D/in.mp4" --scenes --by-size 10M
    [ "$status" -eq 1 ]
    run vt split -i "$D/in.mp4" --by-size 5X
    [ "$status" -eq 1 ]
    run vt split -i "$D/in.mp4" --scenes --threshold 2
    [ "$status" -eq 1 ]
}

# -- recursive ------------------------------------------------------------------------

@test "recursive: -r processes media in sub-folders, the default does not" {
    mkdir -p "$D/tree/sub"
    cp "$D/in.mp4" "$D/tree/top.mp4"
    cp "$D/in.mp4" "$D/tree/sub/deep.mp4"
    run vt trim -i "$D/tree" -s 0 -e 1
    [ "$status" -eq 0 ]
    [ "$(find "$D/tree" -name '*_trimmed_*' | wc -l)" -eq 1 ]
    run vt -r trim -i "$D/tree" -s 0 -e 1
    [ "$status" -eq 0 ]
    [ "$(find "$D/tree/sub" -name '*_trimmed_*' | wc -l)" -eq 1 ]
}

# -- doctor knows the new dependencies --------------------------------------------------

@test "doctor: reports the optional filters and encoders used by the new commands" {
    run vt doctor
    [[ "$output" == *"filter subtitles"* ]]
    [[ "$output" == *"filter loudnorm"* ]]
    [[ "$output" == *"encoder libwebp"* ]]
}

# -- review fixes ----------------------------------------------------------------

@test "merge: an existing output is refused without --force and replaced with it" {
    echo "precious" > "$D/m.mp4"
    run vt merge -i "$D/in.mp4" -i "$D/in.mp4" -o "$D/m.mp4"
    [ "$status" -eq 1 ]
    [[ "$output" == *"--force"* ]]
    [ "$(cat "$D/m.mp4")" = "precious" ]
    run vt --force merge -i "$D/in.mp4" -i "$D/in.mp4" -o "$D/m.mp4"
    [ "$status" -eq 0 ]
    [ "$(cat "$D/m.mp4")" != "precious" ]
}

@test "merge: a single input copied to an existing output is also protected" {
    echo "precious" > "$D/m.mp4"
    run vt merge -i "$D/in.mp4" -o "$D/m.mp4" < /dev/null
    [ "$(cat "$D/m.mp4")" = "precious" ]
}

@test "names: same-named files from different folders do not overwrite each other in --out-dir" {
    mkdir -p "$D/tree/a" "$D/tree/b" "$D/out"
    cp "$D/in.mp4" "$D/tree/a/same.mp4"
    cp "$D/in.mp4" "$D/tree/b/same.mp4"
    run vt -r --out-dir "$D/out" trim -i "$D/tree" -s 0 -e 1
    [ "$status" -eq 0 ]
    [ "$(ls "$D/out" | grep -c '^same_trimmed_')" -eq 2 ]
}

@test "names: the same holds when the folder is processed in parallel" {
    mkdir -p "$D/tree/a" "$D/tree/b" "$D/tree/c" "$D/out"
    for d in a b c; do cp "$D/in.mp4" "$D/tree/$d/same.mp4"; done
    run vt -r --parallel 3 --out-dir "$D/out" trim -i "$D/tree" -s 0 -e 1
    [ "$status" -eq 0 ]
    [ "$(ls "$D/out" | grep -c '^same_trimmed_')" -eq 3 ]
}

@test "names: a percent sign in the file name works for split and multi-thumbnail" {
    cp "$D/in.mp4" "$D/50%.mp4"
    run vt split -i "$D/50%.mp4" -t 2
    [ "$status" -eq 0 ]
    [ "$(ls "$D/50%_clips" | wc -l)" -ge 2 ]
    run vt thumbnail -i "$D/50%.mp4" --count 2
    [ "$status" -eq 0 ]
    [ "$(ls "$D/50%_thumbnails" | wc -l)" -eq 2 ]
}

@test "names: a percent sign in the output folder works for split" {
    mkdir "$D/100%"
    run vt --out-dir "$D/100%" split -i "$D/in.mp4" -t 2
    [ "$status" -eq 0 ]
    [ "$(ls "$D/100%/in_clips" | wc -l)" -ge 2 ]
}

# -- merge asks before re-encoding in the interactive menu -------------------------

# merge_menu_number: the number of "Merge Videos" in the main menu
merge_menu_number() {
    printf '0\n' | env COLUMNS=80 bash "$PROJECT_ROOT/bin/video-tools" 2>&1 | grep -oE '[0-9]+\)  Merge Videos' | grep -oE '^[0-9]+'
}

# two clips that cannot be joined by stream copy: 320x240 and 160x120
make_mismatched_folder() {
    mkdir -p "$D/mix"
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=320x240:r=10 -f lavfi -i sine=d=1 -shortest -c:v libx264 -c:a aac -y "$D/mix/a_big.mp4"
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=160x120:r=10 -f lavfi -i sine=d=1 -shortest -c:v libx264 -c:a aac -y "$D/mix/b_small.mp4"
}

@test "merge in the menu: different clips raise a dialog and Enter re-encodes them" {
    make_mismatched_folder
    num=$(merge_menu_number)
    cd "$D"
    run bash -c "printf '${num}\n$D/mix\n\n\n0\n' | env COLUMNS=80 bash '$PROJECT_ROOT/bin/video-tools' --no-color 2>&1"
    [[ "$output" == *"cannot be joined as they are"* ]]
    [[ "$output" == *"a_big.mp4"*"320x240"* ]]
    [[ "$output" == *"b_small.mp4"*"160x120"* ]]
    [[ "$output" == *"Re-encode and merge them?"* ]]
    out=$(ls "$D"/merged_video_*.mp4)
    [ "$(dims "$out")" = "320,240" ]
}

@test "merge in the menu: answering no cancels without writing anything" {
    make_mismatched_folder
    num=$(merge_menu_number)
    cd "$D"
    run bash -c "printf '${num}\n$D/mix\nn\n\n0\n' | env COLUMNS=80 bash '$PROJECT_ROOT/bin/video-tools' --no-color 2>&1"
    [[ "$output" == *"Merge cancelled"* ]]
    [ "$(ls "$D"/merged_video_*.mp4 2>/dev/null | wc -l)" -eq 0 ]
}

@test "merge in the menu: compatible clips are joined without any question" {
    mkdir -p "$D/same"
    cp "$D/in.mp4" "$D/same/a.mp4"
    cp "$D/in.mp4" "$D/same/b.mp4"
    num=$(merge_menu_number)
    cd "$D"
    run bash -c "printf '${num}\n$D/same\n\n0\n' | env COLUMNS=80 bash '$PROJECT_ROOT/bin/video-tools' --no-color 2>&1"
    [[ "$output" != *"Re-encode and merge them?"* ]]
    [ "$(ls "$D"/merged_video_*.mp4 | wc -l)" -eq 1 ]
}

@test "merge on the command line without a terminal still refuses and never asks" {
    make_mismatched_folder
    run vt merge -i "$D/mix" -o "$D/out.mp4" < /dev/null
    [ "$status" -eq 1 ]
    [[ "$output" == *"--reencode"* ]]
    [[ "$output" != *"Re-encode and merge them?"* ]]
    [ ! -e "$D/out.mp4" ]
}
