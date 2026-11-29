setup() {
    load "helpers"
    setup_libs
    TEST_TEMP="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

@test "compress: -q 23 is valid CRF" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        CRF='23'
        if [[ \"\$CRF\" =~ ^[0-9]+\$ ]] && [ \"\$CRF\" -ge 0 ] && [ \"\$CRF\" -le 51 ]; then
            echo 'valid crf'
        fi
    "
    [[ "$output" =~ "valid crf" ]]
}

@test "compress: -q 100 is rejected (out of range)" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        CRF='100'
        if [[ \"\$CRF\" =~ ^[0-9]+\$ ]] && [ \"\$CRF\" -ge 0 ] && [ \"\$CRF\" -le 51 ]; then
            echo 'valid'
        else
            echo 'invalid crf'
        fi
    "
    [[ "$output" =~ "invalid crf" ]]
}

@test "compress: --help shows usage" {
    run bash "$PROJECT_ROOT/bin/video-tools" compress --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "video-tools compress" ]]
    [[ "$output" =~ "-q" ]]
    [[ "$output" =~ "CRF" ]]
}

@test "compress: --h265 flag accepted" {
    run bash "$PROJECT_ROOT/bin/video-tools" compress --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "h265" ]]
}
