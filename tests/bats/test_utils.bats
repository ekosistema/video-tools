setup() {
    load "helpers"
    setup_libs
    TEST_TEMP="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

@test "absolutize_path: relative path gets PWD prefix" {
    run absolutize_path "foo/bar"
    [[ "$output" == "$PWD/foo/bar" ]]
}

@test "absolutize_path: dot becomes PWD" {
    run absolutize_path "."
    [[ "$output" == "$PWD" ]]
}

@test "absolutize_path: absolute unix path unchanged" {
    result="$(absolutize_path "/etc/passwd")"
    [[ "$result" == "/etc/passwd" ]]
}

@test "absolutize_path: empty input becomes PWD" {
    run absolutize_path ""
    [[ "$output" == "$PWD" ]]
}

@test "absolutize_path: Windows path unchanged" {
    run absolutize_path "C:\Users\test"
    [[ "$output" == "C:\Users\test" ]]
}

@test "absolutize_path: relative with ./ prefix" {
    result="$(absolutize_path "./video.mp4")"
    [[ "$result" == "$PWD/./video.mp4" ]]
}

@test "fix_path_for_wsl: unix path unchanged" {
    ENVIRONMENT="UNIX"
    run fix_path_for_wsl "/home/user/video.mp4"
    [[ "$output" == "/home/user/video.mp4" ]]
}

@test "fix_path_for_wsl: relative path unchanged" {
    ENVIRONMENT="UNIX"
    run fix_path_for_wsl "./video.mp4"
    [[ "$output" == "./video.mp4" ]]
}

@test "fix_path_for_wsl: Windows to WSL conversion" {
    ENVIRONMENT="WSL"
    result="$(fix_path_for_wsl "C:\Users\test\video.mp4")"
    [[ "$result" == "/mnt/c/Users/test/video.mp4" ]]
}

@test "select_file_or_folder: nonexistent path returns error" {
    result=0
    SELECTED_PATH=""
    cd "$TEST_TEMP"
    run select_file_or_folder "test" <<< "/nonexistent_path_xyz123"
    [[ "$status" -eq 1 ]]
}
