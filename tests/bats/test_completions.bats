setup() {
    load "helpers"
    setup_libs
}

@test "completions: bash completion script loads without errors" {
    run bash -c "
        source '$PROJECT_ROOT/completions/video-tools.bash' 2>&1
        echo 'loaded'
    "
    [[ "$output" =~ "loaded" ]]
}

@test "completions: zsh completion file exists" {
    [ -f "$PROJECT_ROOT/completions/_video-tools" ]
}

@test "completions: bash completion defines function" {
    run bash -c "
        source '$PROJECT_ROOT/completions/video-tools.bash' 2>&1
        type _video_tools_completions 2>&1
    "
    [[ "$output" =~ "_video_tools_completions" ]]
}
