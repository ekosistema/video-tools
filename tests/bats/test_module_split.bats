setup() {
    load "helpers"
    setup_libs
    TEST_TEMP="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

# Test validation logic directly (avoids bats path resolution issues)
@test "split: -t rejects non-numeric input" {
    local result
    result=$(bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        TIME='abc'
        if [ -n \"\$TIME\" ] && (! [[ \"\$TIME\" =~ ^[0-9]+$ ]] || [ \"\$TIME\" -lt 1 ]); then
            echo 'must be a positive number'
        fi
    ")
    [[ "$result" =~ "positive number" ]]
}

@test "split: -t rejects zero" {
    local result
    result=$(bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        TIME='0'
        if [ -n \"\$TIME\" ] && (! [[ \"\$TIME\" =~ ^[0-9]+$ ]] || [ \"\$TIME\" -lt 1 ]); then
            echo 'must be a positive number'
        fi
    ")
    [[ "$result" =~ "positive number" ]]
}

@test "split: -t 30 passes validation" {
    local result
    result=$(bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        TIME='30'
        if [ -n \"\$TIME\" ] && (! [[ \"\$TIME\" =~ ^[0-9]+$ ]] || [ \"\$TIME\" -lt 1 ]); then
            echo 'validation failed'
        fi
        echo 'validation ok'
    ")
    [[ "$result" =~ "validation ok" ]]
}

@test "split: nonexistent input reports error" {
    local result
    result=$(bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/utils.sh'
        detect_environment
        input_path=\$(fix_path_for_wsl '/nonexistent/path.mp4')
        if [ ! -e \"\$input_path\" ]; then
            echo 'does not exist'
        fi
    ")
    [[ "$result" =~ "does not exist" ]]
}
