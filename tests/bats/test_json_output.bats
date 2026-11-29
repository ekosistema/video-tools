setup() {
    load "helpers"
    setup_libs
}

@test "bin/video-tools --json is accepted" {
    run bash "$PROJECT_ROOT/bin/video-tools" --version
    [[ "$status" -eq 0 ]]
}

@test "bin/video-tools --json --help shows commands" {
    run bash "$PROJECT_ROOT/bin/video-tools" --json --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "trim" ]]
    [[ "$output" =~ "compress" ]]
}

@test "bin/video-tools --json split --help works" {
    run bash "$PROJECT_ROOT/bin/video-tools" --json split --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "video-tools split" ]]
}

@test "bin/video-tools --pipe is accepted" {
    run bash "$PROJECT_ROOT/bin/video-tools" --pipe --help
    [[ "$status" -eq 0 ]]
}

@test "bin/video-tools --parallel 4 is accepted" {
    run bash "$PROJECT_ROOT/bin/video-tools" --parallel 4 --help
    [[ "$status" -eq 0 ]]
}
