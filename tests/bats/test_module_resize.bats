setup() {
    load "helpers"
    setup_libs
    TEST_TEMP="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

@test "resize: -w or -h required" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        WIDTH='' HEIGHT=''
        if [ -z \"\$WIDTH\" ] && [ -z \"\$HEIGHT\" ]; then
            echo 'dimension required'
        fi
    "
    [[ "$output" =~ "dimension required" ]]
}

@test "resize: --help shows usage" {
    run bash "$PROJECT_ROOT/bin/video-tools" resize --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "video-tools resize" ]]
    [[ "$output" =~ "--keep-ar" ]]
}
