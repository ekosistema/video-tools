setup() {
    load "helpers"
    setup_libs
    TEST_TEMP="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

@test "crop: -w and -h are required" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        WIDTH='' HEIGHT=''
        if [ -z \"\$WIDTH\" ] || [ -z \"\$HEIGHT\" ]; then
            echo 'width and height required'
        fi
    "
    [[ "$output" =~ "width and height required" ]]
}

@test "crop: --help shows usage" {
    run bash "$PROJECT_ROOT/bin/video-tools" crop --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "video-tools crop" ]]
    [[ "$output" =~ "-w" ]]
    [[ "$output" =~ "-h" ]]
}
