setup() {
    load "helpers"
    setup_libs
    export CONFIG_DIR="$BATS_TEST_TMPDIR/config"
    export PRESETS_DIR="$CONFIG_DIR/presets"
    export CONFIG_FILE="$CONFIG_DIR/config"
    export HISTORY_FILE="$CONFIG_DIR/history"
    mkdir -p "$PRESETS_DIR"
}

teardown() {
    rm -rf "$CONFIG_DIR"
}

@test "config: ensure_config_dir creates directories" {
    run bash -c "
        source '$PROJECT_ROOT/lib/config.sh'
        CONFIG_DIR='$CONFIG_DIR'
        PRESETS_DIR='$PRESETS_DIR'
        ensure_config_dir
        [ -d '$CONFIG_DIR' ] && echo 'exists'
    "
    [[ "$output" =~ "exists" ]]
}

@test "config: save and load preserves values" {
    run bash -c "
        source '$PROJECT_ROOT/lib/config.sh'
        source '$PROJECT_ROOT/lib/core.sh'
        CONFIG_DIR='$CONFIG_DIR'
        PRESETS_DIR='$PRESETS_DIR'
        CONFIG_FILE='$CONFIG_FILE'
        config_set parallel 4
        config_set crf 28
        save_config
        CONFIG_PARALLEL_JOBS=''
        CONFIG_DEFAULT_CRF=''
        load_config
        echo \"parallel=\$CONFIG_PARALLEL_JOBS crf=\$CONFIG_DEFAULT_CRF\"
    "
    [[ "$output" =~ "parallel=4" ]]
    [[ "$output" =~ "crf=28" ]]
}

@test "config: preset_save and preset_load round-trip" {
    run bash -c "
        source '$PROJECT_ROOT/lib/config.sh'
        source '$PROJECT_ROOT/lib/core.sh'
        CONFIG_DIR='$CONFIG_DIR'
        PRESETS_DIR='$PRESETS_DIR'
        HISTORY_FILE='/dev/null'
        ensure_config_dir
        preset_save 'test-preset' '-q' '28' '--h265'
        result=\$(preset_load 'test-preset')
        echo \"\$result\"
    "
    [[ "$output" =~ "-q" ]]
    [[ "$output" =~ "28" ]]
    [[ "$output" =~ "--h265" ]]
}

@test "config: preset_list shows saved presets" {
    run bash -c "
        source '$PROJECT_ROOT/lib/config.sh'
        source '$PROJECT_ROOT/lib/core.sh'
        CONFIG_DIR='$CONFIG_DIR'
        PRESETS_DIR='$PRESETS_DIR'
        HISTORY_FILE='/dev/null'
        ensure_config_dir
        preset_save 'mypreset' '-crf' '23'
        preset_list
    "
    [[ "$output" =~ "mypreset" ]]
}

@test "config: preset_delete removes preset" {
    run bash -c "
        source '$PROJECT_ROOT/lib/config.sh'
        source '$PROJECT_ROOT/lib/core.sh'
        CONFIG_DIR='$CONFIG_DIR'
        PRESETS_DIR='$PRESETS_DIR'
        HISTORY_FILE='/dev/null'
        ensure_config_dir
        preset_save 'delete-me' '-x'
        preset_delete 'delete-me'
        [ ! -f '$PRESETS_DIR/delete-me.conf' ] && echo 'deleted'
    "
    [[ "$output" =~ "deleted" ]]
}

@test "config: history_add appends and history_show displays" {
    run bash -c "
        source '$PROJECT_ROOT/lib/config.sh'
        source '$PROJECT_ROOT/lib/core.sh'
        CONFIG_DIR='$CONFIG_DIR'
        PRESETS_DIR='$PRESETS_DIR'
        HISTORY_FILE='$HISTORY_FILE'
        ensure_config_dir
        history_add 'test command'
        history_show
    "
    [[ "$output" =~ "test command" ]]
}
