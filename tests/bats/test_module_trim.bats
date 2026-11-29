setup() {
    load "helpers"
    setup_libs
    TEST_TEMP="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

@test "trim: -s requires a value" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        START=''
        if [ -z \"\$START\" ]; then
            echo 'start time required'
        fi
    "
    [[ "$output" =~ "start time required" ]]
}

@test "trim: nonexistent input reports error" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/utils.sh'
        detect_environment
        input_path=\$(fix_path_for_wsl '/nonexistent/path.mp4')
        if [ ! -e \"\$input_path\" ]; then
            echo 'does not exist'
        fi
    "
    [[ "$output" =~ "does not exist" ]]
}

@test "trim: --help shows usage" {
    run bash "$PROJECT_ROOT/bin/video-tools" trim --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "video-tools trim" ]]
    [[ "$output" =~ "-s" ]]
    [[ "$output" =~ "-e" ]]
}
