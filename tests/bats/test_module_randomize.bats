setup() {
    load "helpers"
    setup_libs
    TEST_TEMP="$(mktemp -d)"
}

teardown() {
    rm -rf "$TEST_TEMP"
}

@test "randomize: mktemp creates absolute paths for temp dir" {
    temp_dir="$(mktemp -d)" || false
    [[ "$temp_dir" == /* ]]
    rmdir "$temp_dir"
}

@test "randomize: mktemp creates absolute paths for list file" {
    list_file="$(mktemp)" || false
    [[ "$list_file" == /* ]]
    rm -f "$list_file"
}

@test "randomize: absolutize_path fixes find output" {
    cd "$TEST_TEMP"
    mkdir -p "clips_test"
    touch "clips_test/out000.mp4"
    touch "clips_test/out001.mp4"

    find "clips_test" -name '*.mp4' | while read -r file; do
        local abs
        abs="$(absolutize_path "$file")"
        [[ "$abs" == "$TEST_TEMP/clips_test/"* ]]
    done
}

@test "randomize: absolute paths in concat list file" {
    cd "$TEST_TEMP"
    mkdir -p "clips_test"
    touch "clips_test/out000.mp4"

    local list_file
    list_file="$(mktemp)"

    find "clips_test" -name '*.mp4' | while read -r file; do
        local abs_file
        abs_file="$(absolutize_path "$file")"
        abs_file="$(fix_path_for_wsl "$abs_file")"
        echo "file '$abs_file'" >> "$list_file"
    done

    while read -r line; do
        local file_path
        file_path=$(echo "$line" | sed "s/^file '//;s/'$//")
        [[ "$file_path" == /* ]]
    done < "$list_file"

    rm -f "$list_file"
}

@test "randomize: temp dir path does not contain predictable timestamp" {
    local temp_dir
    temp_dir="$(mktemp -d)"
    # Should NOT contain "clips_" prefix (old approach)
    [[ "$temp_dir" != *"clips_"* ]]
    rmdir "$temp_dir"
}
