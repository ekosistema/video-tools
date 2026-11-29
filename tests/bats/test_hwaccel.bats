# Hardware encoding (--hwaccel): encoder selection, detection and fallback. Tests that need a
# real GPU skip themselves when NVENC is not usable; everything else runs anywhere.

setup() {
    load "helpers"
    export XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/xdg"
    unset VIDEO_TOOLS_HWACCEL VIDEO_TOOLS_OUTPUT_DIR VIDEO_TOOLS_CRF VIDEO_TOOLS_H265 VT_FORCE VT_HW_KIND
    D="$BATS_TEST_TMPDIR/media"
    mkdir -p "$D"
}

vt() { "$PROJECT_ROOT/bin/video-tools" --no-color "$@"; }

# venc <kind> <args...>: run vt_venc with a pretend resolved hardware kind
venc() {
    local kind="$1"
    shift
    bash -c "
        source '$PROJECT_ROOT/lib/core.sh'; source '$PROJECT_ROOT/lib/utils.sh'
        source '$PROJECT_ROOT/lib/module_common.sh'
        VT_HW_KIND='$kind'
        vt_venc $*
    "
}

# A fake ffmpeg that lists NVENC but cannot encode with it: the probe must see through it
make_broken_gpu_ffmpeg() {
    mkdir -p "$BATS_TEST_TMPDIR/fake"
    cat > "$BATS_TEST_TMPDIR/fake/ffmpeg" <<'FAKE'
#!/bin/bash
case "$*" in
    *-encoders*) echo " V....D h264_nvenc           NVIDIA NVENC H.264 encoder (codec h264)" ;;
    *) exit 1 ;;
esac
FAKE
    chmod +x "$BATS_TEST_TMPDIR/fake/ffmpeg"
    touch "$D/clip.mp4"
}

nvenc_usable() {
    command -v ffmpeg >/dev/null || return 1
    ffmpeg -hide_banner -encoders 2>/dev/null | grep -q " h264_nvenc " || return 1
    ffmpeg -nostdin -v error -f lavfi -i nullsrc=s=256x256:d=0.2 -c:v h264_nvenc -f null - >/dev/null 2>&1
}

codec_of() { ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of csv=p=0 "$1"; }

# -- encoder argument mapping (no hardware needed) -------------------------------

@test "vt_venc: software is the default and keeps the old arguments" {
    [ "$(venc '' h264 23 medium)" = "-c:v libx264 -crf 23 -preset medium" ]
    [ "$(venc '' h265 28 slow)" = "-c:v libx265 -crf 28 -preset slow" ]
    [ "$(venc '' h264 23 medium 800)" = "-c:v libx264 -b:v 800k -preset medium" ]
}

@test "vt_venc: nvenc maps preset and quality (cq = crf + 2) for h264 and hevc" {
    [ "$(venc nvenc h264 23 medium)" = "-c:v h264_nvenc -preset p5 -rc vbr -cq 25 -b:v 0" ]
    [ "$(venc nvenc h265 28 slow)" = "-c:v hevc_nvenc -preset p6 -rc vbr -cq 30 -b:v 0" ]
    [ "$(venc nvenc h264 18 ultrafast)" = "-c:v h264_nvenc -preset p1 -rc vbr -cq 20 -b:v 0" ]
    [ "$(venc nvenc h264 23 veryslow)" = "-c:v h264_nvenc -preset p7 -rc vbr -cq 25 -b:v 0" ]
}

@test "vt_venc: nvenc caps cq at 51 and uses the bitrate when one is given" {
    [ "$(venc nvenc h264 51 fast)" = "-c:v h264_nvenc -preset p4 -rc vbr -cq 51 -b:v 0" ]
    [ "$(venc nvenc h264 23 medium 900)" = "-c:v h264_nvenc -preset p5 -rc vbr -b:v 900k" ]
}

@test "vt_venc: videotoolbox and qsv produce their own options" {
    [ "$(venc videotoolbox h264 23 medium)" = "-c:v h264_videotoolbox -q:v 54" ]
    [ "$(venc videotoolbox h265 28 medium 500)" = "-c:v hevc_videotoolbox -b:v 500k" ]
    [ "$(venc qsv h264 23 fast)" = "-c:v h264_qsv -preset fast -global_quality 23" ]
    [ "$(venc qsv h265 28 veryslow 700)" = "-c:v hevc_qsv -preset veryslow -b:v 700k" ]
}

# -- flag, config and fallback (no hardware needed) --------------------------------

@test "hwaccel: an unknown value is rejected" {
    run vt --hwaccel bogus --dry-run trim -i "$D/none.mp4" -s 0
    [ "$status" -eq 2 ]
    [[ "$output" == *"--hwaccel needs"* ]]
    run vt --hwaccel
    [ "$status" -eq 2 ]
}

@test "hwaccel: off keeps software encoding, even on a machine with a GPU" {
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=64x64:r=5 -c:v libx264 -y "$D/in.mp4"
    run vt --hwaccel off --dry-run compress -i "$D/in.mp4"
    [[ "$output" == *"libx264"* ]]
    [[ "$output" != *"Hardware encoding"* ]]
    VIDEO_TOOLS_HWACCEL=off run vt --dry-run compress -i "$D/in.mp4"
    [[ "$output" == *"libx264"* ]]
}

@test "hwaccel: the default is auto, and without a working GPU it falls back silently" {
    make_broken_gpu_ffmpeg
    # nothing was asked for: no GPU, no noise
    PATH="$BATS_TEST_TMPDIR/fake:$PATH" run vt --dry-run trim -i "$D/clip.mp4" -s 0 -e 1 --reencode
    [ "$status" -eq 0 ]
    [[ "$output" == *"libx264"* ]]
    [[ "$output" != *"No usable hardware encoder"* ]]
    [[ "$output" != *"Hardware encoding"* ]]
    # the same command with auto asked for explicitly does say so
    PATH="$BATS_TEST_TMPDIR/fake:$PATH" run vt --hwaccel auto --dry-run trim -i "$D/clip.mp4" -s 0 -e 1 --reencode
    [[ "$output" == *"No usable hardware encoder"* ]]
}

@test "hwaccel: config and flag can turn the default off" {
    run vt config set hwaccel off
    [ "$status" -eq 0 ]
    run vt config show
    [[ "$output" == *"hwaccel:"*"off"* ]]
    run vt config unset hwaccel
    run vt config show
    [[ "$output" == *"hwaccel:"*"auto"* ]]
}

@test "hwaccel: an explicit kind that does not work stops with a clear message" {
    make_broken_gpu_ffmpeg
    PATH="$BATS_TEST_TMPDIR/fake:$PATH" run vt --hwaccel nvenc --dry-run trim -i "$D/clip.mp4" -s 0 -e 1
    [ "$status" -eq 1 ]
    [[ "$output" == *"not usable"* ]]
    [[ "$output" == *"doctor"* ]]
}

@test "hwaccel: auto falls back to the CPU and says so when the GPU does not work" {
    make_broken_gpu_ffmpeg
    PATH="$BATS_TEST_TMPDIR/fake:$PATH" run vt --hwaccel auto --dry-run trim -i "$D/clip.mp4" -s 0 -e 1 --reencode
    [ "$status" -eq 0 ]
    [[ "$output" == *"No usable hardware encoder"* ]]
    [[ "$output" == *"libx264"* ]]
}

@test "hwaccel: it can be saved in the config, overridden by the flag, and validated" {
    run vt config set hwaccel bogus
    [ "$status" -eq 1 ]
    run vt config set hwaccel qsv
    [ "$status" -eq 0 ]
    run vt config show
    [[ "$output" == *"hwaccel:"*"qsv"* ]]

    make_broken_gpu_ffmpeg
    # the saved qsv setting is honoured (the fake ffmpeg cannot do it, so this must fail) ...
    PATH="$BATS_TEST_TMPDIR/fake:$PATH" run vt --dry-run trim -i "$D/clip.mp4" -s 0 -e 1
    [ "$status" -eq 1 ]
    [[ "$output" == *"'qsv'"* ]]
    # ... and the flag wins over it
    PATH="$BATS_TEST_TMPDIR/fake:$PATH" run vt --hwaccel off --dry-run trim -i "$D/clip.mp4" -s 0 -e 1 --reencode
    [ "$status" -eq 0 ]
    [[ "$output" == *"libx264"* ]]
}

@test "hwaccel: the environment variable sets the default too" {
    make_broken_gpu_ffmpeg
    VIDEO_TOOLS_HWACCEL=nvenc PATH="$BATS_TEST_TMPDIR/fake:$PATH" run vt --dry-run trim -i "$D/clip.mp4" -s 0 -e 1
    [ "$status" -eq 1 ]
    [[ "$output" == *"'nvenc'"* ]]
}

@test "hwaccel: history keeps the flag so a replay uses the same encoder" {
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=64x64:r=5 -c:v libx264 -y "$D/in.mp4"
    run vt --hwaccel off trim -i "$D/in.mp4" -s 0 -e 1
    [ "$status" -eq 0 ]
    run vt history
    [[ "$output" == *"--hwaccel off trim"* ]]
}

@test "hwaccel: doctor reports the hardware encoders it finds" {
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    run vt doctor
    [[ "$output" == *"hardware"* ]]
}

# -- real GPU (skipped without a working NVENC) ------------------------------------

@test "gpu: doctor sees NVENC as usable" {
    nvenc_usable || skip "no usable NVENC"
    run vt doctor
    [[ "$output" == *"hardware nvenc"*"usable"* ]]
}

@test "gpu: auto picks NVENC and compress produces h264 and hevc through it" {
    nvenc_usable || skip "no usable NVENC"
    ffmpeg -v error -f lavfi -i testsrc=d=2:s=320x240:r=10 -f lavfi -i sine=d=2 -shortest -c:v libx264 -c:a aac -y "$D/in.mp4"
    run vt --hwaccel auto --dry-run compress -i "$D/in.mp4"
    [[ "$output" == *"Hardware encoding: nvenc"* ]]
    [[ "$output" == *"h264_nvenc"* ]]

    run vt --hwaccel nvenc compress -i "$D/in.mp4" -q 28 -o "$D/h264.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" == *"encoder: h264_nvenc"* ]]
    [ "$(codec_of "$D/h264.mp4")" = "h264" ]

    run vt --hwaccel nvenc compress -i "$D/in.mp4" --h265 -o "$D/hevc.mp4"
    [ "$status" -eq 0 ]
    [ "$(codec_of "$D/hevc.mp4")" = "hevc" ]
}

@test "gpu: --target-size works through NVENC and lands near the target" {
    nvenc_usable || skip "no usable NVENC"
    ffmpeg -v error -f lavfi -i testsrc2=d=4:s=640x360:r=25 -f lavfi -i sine=d=4 -shortest -c:v libx264 -c:a aac -y "$D/in.mp4"
    run vt --hwaccel nvenc compress -i "$D/in.mp4" --target-size 300K -o "$D/t.mp4"
    [ "$status" -eq 0 ]
    size=$(wc -c < "$D/t.mp4")
    [ "$size" -gt 100000 ] && [ "$size" -lt 700000 ]
}

@test "gpu: every re-encoding command can use it" {
    nvenc_usable || skip "no usable NVENC"
    ffmpeg -v error -f lavfi -i testsrc=d=3:s=320x240:r=10 -f lavfi -i sine=d=3 -shortest -c:v libx264 -g 10 -c:a aac -y "$D/in.mp4"
    ffmpeg -v error -i "$D/in.mp4" -c copy -y "$D/in.mov"
    run vt --hwaccel nvenc rotate -i "$D/in.mp4" -a 90 -o "$D/rot.mp4";            [ "$status" -eq 0 ]
    run vt --hwaccel nvenc speed -i "$D/in.mp4" -f 2 -o "$D/speed.mp4";            [ "$status" -eq 0 ]
    run vt --hwaccel nvenc trim -i "$D/in.mp4" -s 0.5 -e 2 --reencode -o "$D/trim.mp4"; [ "$status" -eq 0 ]
    run vt --hwaccel nvenc convert-prores -i "$D/in.mov" -o "$D/prores.mp4";       [ "$status" -eq 0 ]
    run vt --hwaccel nvenc merge -i "$D/in.mp4" -i "$D/in.mp4" --reencode -o "$D/merged.mp4"; [ "$status" -eq 0 ]
    for f in rot speed trim prores merged; do
        [ "$(codec_of "$D/$f.mp4")" = "h264" ] || { echo "$f is not h264"; false; }
    done
}

@test "gpu: parallel workers inherit the decision" {
    nvenc_usable || skip "no usable NVENC"
    mkdir "$D/folder"
    for n in a b c; do
        ffmpeg -v error -f lavfi -i testsrc=d=1:s=160x120:r=10 -c:v libx264 -y "$D/folder/$n.mp4"
    done
    run vt --parallel 3 --hwaccel nvenc compress -i "$D/folder" -q 30
    [ "$status" -eq 0 ]
    [ "$(find "$D/folder" -name '*_compressed_*' | wc -l)" -eq 3 ]
    # the probe ran once in the entry point, not once per worker
    [ "$(printf '%s\n' "$output" | grep -c 'Hardware encoding')" -eq 1 ]
}

@test "gpu: with no flag at all the GPU is used, and only when something is re-encoded" {
    nvenc_usable || skip "no usable NVENC"
    ffmpeg -v error -f lavfi -i testsrc=d=2:s=320x240:r=10 -f lavfi -i sine=d=2 -shortest -c:v libx264 -g 10 -c:a aac -y "$D/in.mp4"
    run vt --dry-run compress -i "$D/in.mp4"
    [[ "$output" == *"Hardware encoding: nvenc"* ]]
    [[ "$output" == *"h264_nvenc"* ]]
    # commands that never re-encode do not even look for a GPU
    run vt trim -i "$D/in.mp4" -s 0 -e 1 -o "$D/copy.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" != *"Hardware encoding"* ]]
    run vt info -i "$D/in.mp4"
    [[ "$output" != *"Hardware encoding"* ]]
}

@test "gpu: the decision is announced once per run, also for a folder in parallel" {
    nvenc_usable || skip "no usable NVENC"
    mkdir "$D/folder"
    for n in a b c d; do
        ffmpeg -v error -f lavfi -i testsrc=d=1:s=160x120:r=10 -c:v libx264 -y "$D/folder/$n.mp4"
    done
    run vt --parallel 4 compress -i "$D/folder" -q 30
    [ "$status" -eq 0 ]
    [ "$(find "$D/folder" -name '*_compressed_*' | wc -l)" -eq 4 ]
    [ "$(printf '%s\n' "$output" | grep -c 'Hardware encoding')" -eq 1 ]
    run vt compress -i "$D/folder/a.mp4" -q 30 -o "$D/a_out.mp4"
    [ "$(printf '%s\n' "$output" | grep -c 'Hardware encoding')" -eq 1 ]
    [ "$(codec_of "$D/a_out.mp4")" = "h264" ]
}

@test "gpu: --hwaccel off really goes back to the CPU" {
    nvenc_usable || skip "no usable NVENC"
    ffmpeg -v error -f lavfi -i testsrc=d=1:s=160x120:r=10 -c:v libx264 -y "$D/in.mp4"
    run vt --hwaccel off compress -i "$D/in.mp4" -o "$D/cpu.mp4"
    [ "$status" -eq 0 ]
    [[ "$output" == *"encoder: libx264"* ]]
    [[ "$output" != *"Hardware encoding"* ]]
}
