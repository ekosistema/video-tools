setup() {
    load "helpers"
    setup_libs
    TEST_TEMP="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

@test "speed: -f 2.0 is valid factor" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        FACTOR='2.0'
        if [[ \"\$FACTOR\" =~ ^[0-9]+\.?[0-9]*\$ ]]; then
            echo 'valid factor'
        fi
    "
    [[ "$output" =~ "valid factor" ]]
}

@test "speed: -f 0.5 is valid factor" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        FACTOR='0.5'
        if [[ \"\$FACTOR\" =~ ^[0-9]+\.?[0-9]*\$ ]]; then
            echo 'valid factor'
        fi
    "
    [[ "$output" =~ "valid factor" ]]
}

@test "speed: -f abc is rejected" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        FACTOR='abc'
        if ! [[ \"\$FACTOR\" =~ ^[0-9]+\.?[0-9]*\$ ]]; then
            echo 'invalid factor'
        fi
    "
    [[ "$output" =~ "invalid factor" ]]
}

@test "speed: --help shows usage" {
    run bash "$PROJECT_ROOT/bin/video-tools" speed --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "video-tools speed" ]]
    [[ "$output" =~ "-f" ]]
}

# -- Regression: audio tempo and filtergraph (atempo used to be inverted) --

@test "speed: build_atempo_chain uses the same factor as the video" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'; source '$PROJECT_ROOT/lib/utils.sh'
        source '$PROJECT_ROOT/modules/speed.sh'
        build_atempo_chain 2
    "
    [ "$output" = "atempo=2.0000" ]
}

@test "speed: build_atempo_chain chains outside the 0.5-2.0 range" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'; source '$PROJECT_ROOT/lib/utils.sh'
        source '$PROJECT_ROOT/modules/speed.sh'
        build_atempo_chain 4; echo; build_atempo_chain 0.25
    "
    [[ "${lines[0]}" == "atempo=2.0,atempo=2.0000" ]]
    [[ "${lines[1]}" == "atempo=0.5,atempo=0.5000" ]]
}

@test "speed: speed_factor_valid accepts 0.1-10 and rejects the rest" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'; source '$PROJECT_ROOT/lib/utils.sh'
        source '$PROJECT_ROOT/modules/speed.sh'
        speed_factor_valid 0.1 && speed_factor_valid 10 && speed_factor_valid 2.5 || exit 1
        speed_factor_valid 0.05 && exit 2
        speed_factor_valid 11 && exit 3
        speed_factor_valid abc && exit 4
        exit 0
    "
    [ "$status" -eq 0 ]
}

@test "speed: output with audio lasts duration/factor (ffmpeg integration)" {
    command -v ffmpeg >/dev/null || skip "ffmpeg not available"
    ffmpeg -v error -f lavfi -i testsrc=d=4:s=160x120:r=10 -f lavfi -i sine=d=4 -shortest -c:v libx264 -c:a aac -y "$TEST_TEMP/in.mp4"
    run "$PROJECT_ROOT/bin/video-tools" speed -i "$TEST_TEMP/in.mp4" -f 2 -o "$TEST_TEMP/out.mp4"
    [ "$status" -eq 0 ]
    dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$TEST_TEMP/out.mp4")
    awk -v d="$dur" 'BEGIN { exit !(d > 1.8 && d < 2.3) }'
    ffprobe -v error -show_entries stream=codec_type -of csv=p=0 "$TEST_TEMP/out.mp4" | grep -q audio
}

@test "speed: invalid factor exits with code 1" {
    run "$PROJECT_ROOT/bin/video-tools" speed -i "$TEST_TEMP/x.mp4" -f abc
    [ "$status" -eq 1 ]
}
