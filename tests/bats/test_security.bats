setup() {
    load "helpers"
    setup_libs
    export CONFIG_DIR="$BATS_TEST_TMPDIR/config"
    export PRESETS_DIR="$CONFIG_DIR/presets"
    export CONFIG_FILE="$CONFIG_DIR/config"
    export QUEUE_FILE="$CONFIG_DIR/queue"
    mkdir -p "$PRESETS_DIR"
}

teardown() {
    rm -rf "$CONFIG_DIR"
}

@test "security: tampered config file is parsed, never executed" {
    marker="$BATS_TEST_TMPDIR/pwned"
    cat > "$CONFIG_FILE" <<CONF
VIDEO_TOOLS_PARALLEL="4"
touch $marker
VIDEO_TOOLS_CRF="\$(touch $marker)"
CONF
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/config.sh'
        CONFIG_DIR='$CONFIG_DIR'; CONFIG_FILE='$CONFIG_FILE'; PRESETS_DIR='$PRESETS_DIR'
        load_config
        echo \"parallel=\$CONFIG_PARALLEL_JOBS crf=[\$CONFIG_DEFAULT_CRF]\"
    "
    [ ! -e "$marker" ]
    [[ "$output" =~ "parallel=4" ]]
    [[ "$output" =~ "crf=[]" ]]
}

@test "security: config set rejects invalid values and does not persist them" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/config.sh'
        CONFIG_DIR='$CONFIG_DIR'; CONFIG_FILE='$CONFIG_FILE'; PRESETS_DIR='$PRESETS_DIR'
        config_set crf 'abc' && exit 1
        config_set crf '99' && exit 2
        config_set parallel '\$(id)' && exit 3
        config_set bogus 1 && exit 4
        config_set crf 28 || exit 5
        exit 0
    "
    [ "$status" -eq 0 ]
}

@test "security: environment variables override the config file" {
    printf 'VIDEO_TOOLS_CRF="30"\n' > "$CONFIG_FILE"
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/config.sh'
        CONFIG_DIR='$CONFIG_DIR'; CONFIG_FILE='$CONFIG_FILE'; PRESETS_DIR='$PRESETS_DIR'
        VIDEO_TOOLS_CRF=18 load_config
        echo \"crf=\$CONFIG_DEFAULT_CRF\"
    "
    [[ "$output" =~ "crf=18" ]]
}

@test "security: preset names cannot traverse directories" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/config.sh'
        CONFIG_DIR='$CONFIG_DIR'; PRESETS_DIR='$PRESETS_DIR'; HISTORY_FILE=/dev/null
        preset_save '../evil' '-x' && exit 1
        preset_save '.hidden' '-x' && exit 2
        preset_save 'a/b' '-x' && exit 3
        preset_save 'good-name_1.0' '-x' || exit 4
        exit 0
    "
    [ "$status" -eq 0 ]
    [ ! -e "$CONFIG_DIR/evil.conf" ]
}

@test "security: queue runs arguments literally (no eval, spaces and metacharacters kept)" {
    marker="$BATS_TEST_TMPDIR/pwned"
    fake="$BATS_TEST_TMPDIR/fake-vt"
    cat > "$fake" <<'FAKE'
#!/bin/bash
# Records each received argument on its own line
for a in "$@"; do printf '%s\n' "$a"; done > "$FAKE_OUT"
FAKE
    chmod +x "$fake"
    export FAKE_OUT="$BATS_TEST_TMPDIR/args.out"
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/config.sh'
        source '$PROJECT_ROOT/lib/queue.sh'
        CONFIG_DIR='$CONFIG_DIR'; QUEUE_FILE='$QUEUE_FILE'; PRESETS_DIR='$PRESETS_DIR'
        VT_BIN='$fake'
        queue_init
        queue_add trim 'job' -i 'my file; touch $marker \$(touch $marker).mp4' -s 1
        QUEUE_ITEMS=(); queue_load_from_file
        queue_run_all >/dev/null
    "
    [ "$status" -eq 0 ]
    [ ! -e "$marker" ]
    [ "$(sed -n 1p "$FAKE_OUT")" = "trim" ]
    [ "$(sed -n 3p "$FAKE_OUT")" = "my file; touch $marker \$(touch $marker).mp4" ]
    [ "$(wc -l < "$FAKE_OUT")" -eq 5 ]
}

@test "security: queue rejects invalid module names and newlines" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/config.sh'
        source '$PROJECT_ROOT/lib/queue.sh'
        CONFIG_DIR='$CONFIG_DIR'; QUEUE_FILE='$QUEUE_FILE'; PRESETS_DIR='$PRESETS_DIR'
        queue_init
        queue_add 'trim; id' 'job' -i a.mp4 >/dev/null 2>&1 && exit 1
        queue_add trim 'job' \$'-i\nb.mp4' >/dev/null 2>&1 && exit 2
        exit 0
    "
    [ "$status" -eq 0 ]
}

@test "security: queue stops and reports failure when a job fails" {
    fake="$BATS_TEST_TMPDIR/fail-vt"
    printf '#!/bin/bash\nexit 3\n' > "$fake"; chmod +x "$fake"
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/config.sh'
        source '$PROJECT_ROOT/lib/queue.sh'
        CONFIG_DIR='$CONFIG_DIR'; QUEUE_FILE='$QUEUE_FILE'; PRESETS_DIR='$PRESETS_DIR'
        VT_BIN='$fake'
        queue_init
        queue_add trim 'first' -i a.mp4 >/dev/null
        queue_add trim 'second' -i b.mp4 >/dev/null
        queue_run_all
    "
    [ "$status" -eq 1 ]
    [[ "$output" == *"Job 1 failed"* ]]
    [[ "$output" != *"Job 2/"* ]]
}

# -- Input validation ---------------------------------------------------------

vt() { "$PROJECT_ROOT/bin/video-tools" "$@"; }

@test "validation: crop rejects non-numeric width (filter injection)" {
    touch "$BATS_TEST_TMPDIR/a.mp4"
    run vt crop -i "$BATS_TEST_TMPDIR/a.mp4" -w '100:h=1,drawtext=x' -h 50
    [ "$status" -eq 1 ]
    [[ "$output" == *"Width"* ]]
}

@test "validation: resize rejects non-numeric height" {
    touch "$BATS_TEST_TMPDIR/a.mp4"
    run vt resize -i "$BATS_TEST_TMPDIR/a.mp4" -w 640 -h 'abc'
    [ "$status" -eq 1 ]
}

@test "validation: stabilize rejects out-of-range shakiness" {
    touch "$BATS_TEST_TMPDIR/a.mp4"
    run vt stabilize -i "$BATS_TEST_TMPDIR/a.mp4" --shakiness 99
    [ "$status" -eq 1 ]
    [[ "$output" == *"Shakiness"* ]]
}

@test "validation: thumbnail rejects malformed size and unknown format" {
    touch "$BATS_TEST_TMPDIR/a.mp4"
    run vt thumbnail -i "$BATS_TEST_TMPDIR/a.mp4" -t 1 -s '640;x'
    [ "$status" -eq 1 ]
    run vt thumbnail -i "$BATS_TEST_TMPDIR/a.mp4" -t 1 --format 'jpg;rm'
    [ "$status" -eq 1 ]
}

@test "validation: trim rejects bad times and end before start" {
    touch "$BATS_TEST_TMPDIR/a.mp4"
    run vt trim -i "$BATS_TEST_TMPDIR/a.mp4" -s 'x;y' -e 10
    [ "$status" -eq 1 ]
    run vt trim -i "$BATS_TEST_TMPDIR/a.mp4" -s 00:30 -e 10
    [ "$status" -eq 1 ]
    [[ "$output" == *"after start"* ]]
}

@test "validation: compress rejects CRF out of range, bad preset and bad target size" {
    touch "$BATS_TEST_TMPDIR/a.mp4"
    run vt compress -i "$BATS_TEST_TMPDIR/a.mp4" -q 99
    [ "$status" -eq 1 ]
    run vt compress -i "$BATS_TEST_TMPDIR/a.mp4" --preset 'x;y'
    [ "$status" -eq 1 ]
    run vt compress -i "$BATS_TEST_TMPDIR/a.mp4" --target-size '5G;id'
    [ "$status" -eq 1 ]
}

@test "validation: output equal to input is refused" {
    touch "$BATS_TEST_TMPDIR/a.mp4"
    run vt trim -i "$BATS_TEST_TMPDIR/a.mp4" -s 0 -e 1 -o "$BATS_TEST_TMPDIR/a.mp4"
    [ "$status" -eq 1 ]
    [[ "$output" == *"different from the input"* ]]
}

@test "validation: output starting with a dash is refused" {
    touch "$BATS_TEST_TMPDIR/a.mp4"
    run vt trim -i "$BATS_TEST_TMPDIR/a.mp4" -s 0 -e 1 -o '-y'
    [ "$status" -eq 1 ]
}

@test "validation: input paths starting with a dash are made safe" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'; source '$PROJECT_ROOT/lib/utils.sh'
        fix_path_for_wsl '-evil.mp4'
    "
    [ "$output" = "./-evil.mp4" ]
}

@test "validation: time helpers accept valid forms and reject garbage" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'; source '$PROJECT_ROOT/lib/utils.sh'
        for t in 5 90 1.5 01:30 00:01:30.5; do is_time_value \$t || exit 1; done
        for t in '' abc '1:99' '1;2' '-5'; do is_time_value \"\$t\" && exit 2; done
        [ \"\$(time_to_seconds 01:30)\" = 90 ] || exit 3
        exit 0
    "
    [ "$status" -eq 0 ]
}
