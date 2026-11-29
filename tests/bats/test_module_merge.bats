setup() {
    load "helpers"
    setup_libs
    TEST_TEMP="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

@test "merge: absolute paths in concat list file" {
    cd "$TEST_TEMP"

    # Create mock video files
    touch "video1.mp4"
    touch "video2.mp4"

    # Create a concat list with absolutize_path + fix_path_for_wsl
    local list_file
    list_file="$(mktemp)"

    for f in *.mp4; do
        local abs_path
        abs_path="$(absolutize_path "$f")"
        abs_path="$(fix_path_for_wsl "$abs_path")"
        echo "file '$abs_path'" >> "$list_file"
    done

    # Check all paths in the list are absolute
    while read -r line; do
        local file_path
        file_path=$(echo "$line" | sed "s/^file '//;s/'$//")
        [[ "$file_path" == /* ]] || [[ "$file_path" =~ ^[a-zA-Z]: ]]
    done < "$list_file"

    rm -f "$list_file"
}

@test "merge: absolutize_path fixes relative glob paths" {
    cd "$TEST_TEMP"

    mkdir -p "subdir"
    touch "subdir/video1.mp4"
    touch "subdir/video2.mp4"

    local resolved=()
    for f in "subdir"/*.mp4; do
        [ -f "$f" ] && resolved+=("$f")
    done

    for f in "${resolved[@]}"; do
        local abs
        abs="$(absolutize_path "$f")"
        [[ "$abs" == "$TEST_TEMP/subdir/"* ]]
    done
}

@test "merge: single file warning with confirm denied" {
    cd "$TEST_TEMP"
    touch "single.mp4"

    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/utils.sh'
        detect_environment
        echo 'n' | confirm_action 'Test?' 'N'
    "
    [[ "$status" -eq 1 ]]
}

@test "merge: absolute paths resolve correctly with CWD change" {
    mkdir -p "$TEST_TEMP/subdir"
    cd "$TEST_TEMP"
    touch "video.mp4"

    local abs
    abs="$(absolutize_path "video.mp4")"
    [[ "$abs" == "$TEST_TEMP/video.mp4" ]]
}
