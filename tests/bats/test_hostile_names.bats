# Security sweep: file names built to break shell quoting must be handled as plain text by
# every kind of module. Success means: exit 0, a real output, and no injected command ran
# (an injected "touch PWNED" would leave a PWNED file in the working directory).

setup() {
    load "helpers"
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    export XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/xdg"
    unset VIDEO_TOOLS_OUTPUT_DIR VIDEO_TOOLS_CRF VIDEO_TOOLS_H265 VIDEO_TOOLS_PARALLEL VT_FORCE VT_RECURSIVE
    D="$BATS_TEST_TMPDIR/media"
    mkdir -p "$D"
    ffmpeg -v error -f lavfi -i testsrc=d=2:s=64x64:r=10 -f lavfi -i sine=d=2 -shortest \
        -c:v libx264 -g 10 -c:a aac -y "$D/clip.mp4"
    cd "$D"
    HOSTILE=(
        'two words.mp4'
        "it's.mp4"
        'we"ird.mp4'
        '$(touch PWNED).mp4'
        '`touch PWNED`.mp4'
        'semi;colon && touch PWNED.mp4'
        'amp&ersand|pipe.mp4'
        'glob*star[1].mp4'
        '-dash.mp4'
        '#hash.mp4'
        '50%.mp4'
        '%d%s.mp4'
        '~tilde.mp4'
        'ünïcödé 日本.mp4'
    )
}

vt() { "$PROJECT_ROOT/bin/video-tools" --no-color "$@"; }

# for_each_hostile <module> [args...]: run once per hostile name, input given as -i <name>.
# Fails with the offending name on the first problem.
for_each_hostile() {
    local name before after
    for name in "${HOSTILE[@]}"; do
        cp clip.mp4 "./$name"
        before=$(find . -mindepth 1 -maxdepth 1 | wc -l)
        run vt "$1" -i "$name" "${@:2}"
        [ "$status" -eq 0 ] || { echo "FAILED for name: $name"; echo "$output"; return 1; }
        after=$(find . -mindepth 1 -maxdepth 1 | wc -l)
        [ ! -e PWNED ] || { echo "INJECTION through name: $name"; return 1; }
        if [ "$1" != "info" ]; then
            [ "$after" -gt "$before" ] || { echo "no output created for name: $name"; echo "$output"; return 1; }
        fi
        rm -rf -- "./$name" ./*_trimmed_* ./*_thumb_* ./*_compressed_* ./*_rotated_* ./*_no_audio_* ./*_clips ./*_animated_* 2>/dev/null
    done
}

@test "hostile names: trim" {
    for_each_hostile trim -s 0 -e 1
}

@test "hostile names: compress" {
    for_each_hostile compress -q 40
}

@test "hostile names: thumbnail" {
    for_each_hostile thumbnail -t 1
}

@test "hostile names: info (read only)" {
    for_each_hostile info
}

@test "hostile names: rotate and remove-audio" {
    for_each_hostile rotate -a 90
    for_each_hostile remove-audio
}

@test "hostile names: split writes its clips folder next to a weird name" {
    for_each_hostile split -t 1
}

@test "hostile names: gif" {
    for_each_hostile gif --width 32 --fps 5
}

@test "hostile names: merge builds a valid concat list from them" {
    cp clip.mp4 "it's a.mp4"
    cp clip.mp4 'b "q" $(touch PWNED).mp4'
    cp -- clip.mp4 '-lead.mp4'
    run vt merge -i "it's a.mp4" -i 'b "q" $(touch PWNED).mp4' -i ./-lead.mp4 -o merged.mp4
    [ "$status" -eq 0 ]
    [ ! -e PWNED ]
    awk -v d="$(ffprobe -v error -show_entries format=duration -of csv=p=0 merged.mp4)" 'BEGIN { exit !(d > 5.5 && d < 6.6) }'
}

@test "hostile names: merge refuses a newline in a file name (the concat format cannot express it)" {
    cp clip.mp4 $'line\nbreak.mp4'
    cp clip.mp4 plain.mp4
    run vt merge -i $'line\nbreak.mp4' -i plain.mp4 -o merged.mp4
    [ "$status" -eq 1 ]
    [[ "$output" == *"newline"* ]]
    [ ! -e merged.mp4 ]
}

@test "hostile names: a newline in a name does not break single-file commands" {
    cp clip.mp4 $'line\nbreak.mp4'
    run vt trim -i $'line\nbreak.mp4' -s 0 -e 1
    [ "$status" -eq 0 ]
    [ ! -e PWNED ]
}

@test "hostile names: hostile output names given with -o are written literally" {
    run vt trim -i clip.mp4 -s 0 -e 1 -o '$(touch PWNED) out.mp4'
    [ "$status" -eq 0 ]
    [ ! -e PWNED ]
    [ -s '$(touch PWNED) out.mp4' ]
}

@test "hostile names: --out-dir with spaces and quotes" {
    mkdir -p "out dir 'x'"
    run vt --out-dir "out dir 'x'" trim -i clip.mp4 -s 0 -e 1
    [ "$status" -eq 0 ]
    [ "$(ls "out dir 'x'" | grep -c _trimmed_)" -eq 1 ]
}

@test "hostile names: history replays a run with spaces and metacharacters exactly" {
    cp clip.mp4 'rep lay;x.mp4'
    run vt --force trim -i 'rep lay;x.mp4' -s 0 -e 1 -o 'first run.mp4'
    [ "$status" -eq 0 ]
    # the stored entry carries --force, so replaying over the existing output works
    run vt history --rerun 1
    [ "$status" -eq 0 ]
    [ ! -e PWNED ]
}
