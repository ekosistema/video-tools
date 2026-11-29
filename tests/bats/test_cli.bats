setup() {
    load "helpers"
}

@test "bin/video-tools --version shows 3.0.0" {
    run bash "$PROJECT_ROOT/bin/video-tools" --version
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "3.0.0" ]]
}

@test "bin/video-tools -V shows version" {
    run bash "$PROJECT_ROOT/bin/video-tools" -V
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "3.0.0" ]]
}

@test "bin/video-tools --no-color --help shows all commands" {
    run bash "$PROJECT_ROOT/bin/video-tools" --no-color --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "split" ]]
    [[ "$output" =~ "merge" ]]
    [[ "$output" =~ "remove-audio" ]]
    [[ "$output" =~ "extract-audio" ]]
    [[ "$output" =~ "randomize" ]]
    [[ "$output" =~ "convert-prores" ]]
    [[ "$output" =~ "trim" ]]
    [[ "$output" =~ "speed" ]]
    [[ "$output" =~ "compress" ]]
    [[ "$output" =~ "crop" ]]
    [[ "$output" =~ "resize" ]]
    [[ "$output" =~ "stabilize" ]]
    [[ "$output" =~ "thumbnail" ]]
    [[ "$output" =~ "watch" ]]
    [[ "$output" =~ "run-job" ]]
    [[ "$output" =~ "preset" ]]
    [[ "$output" =~ "config" ]]
    [[ "$output" =~ "history" ]]
    [[ "$output" =~ "Global Options" ]]
    [[ "$output" =~ "--json" ]]
    [[ "$output" =~ "--pipe" ]]
    [[ "$output" =~ "--parallel" ]]
}

@test "bin/video-tools split --help shows split usage" {
    run bash "$PROJECT_ROOT/bin/video-tools" split --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "video-tools split" ]]
    [[ "$output" =~ "-i <input>" ]]
    [[ "$output" =~ "-t <seconds>" ]]
}

@test "bin/video-tools merge --help shows merge usage" {
    run bash "$PROJECT_ROOT/bin/video-tools" merge --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "video-tools merge" ]]
    [[ "$output" =~ "-i <path>" ]]
}

@test "bin/video-tools unknown command fails" {
    run bash "$PROJECT_ROOT/bin/video-tools" nonexistent
    [[ "$status" -eq 2 ]]
    [[ "$output" =~ "Unknown command" ]]
}

@test "bin/video-tools split -h works (short flag)" {
    run bash "$PROJECT_ROOT/bin/video-tools" split -h
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "video-tools split" ]]
}

@test "bin/video-tools with unknown global flag fails" {
    run bash "$PROJECT_ROOT/bin/video-tools" --bogus-flag
    [[ "$status" -eq 2 ]]
    [[ "$output" =~ "Unknown global option" ]]
}

@test "modules/split.sh --help works directly" {
    run bash "$PROJECT_ROOT/modules/split.sh" --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "video-tools split" ]]
}

@test "modules/merge.sh --help works directly" {
    run bash "$PROJECT_ROOT/modules/merge.sh" --help
    [[ "$status" -eq 0 ]]
    [[ "$output" =~ "video-tools merge" ]]
}
