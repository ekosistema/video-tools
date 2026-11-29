setup() {
    load "helpers"
    setup_libs
    export CONFIG_DIR="$BATS_TEST_TMPDIR/config"
    export QUEUE_FILE="$CONFIG_DIR/queue"
    mkdir -p "$CONFIG_DIR"
}

teardown() {
    rm -rf "$CONFIG_DIR"
}

@test "queue: init clears items" {
    run bash -c "
        source '$PROJECT_ROOT/lib/config.sh'
        source '$PROJECT_ROOT/lib/queue.sh'
        CONFIG_DIR='$CONFIG_DIR'
        QUEUE_FILE='$QUEUE_FILE'
        queue_init
        queue_add 'test-mod' 'test job' '-i input.mp4'
        queue_init
        [ \${#QUEUE_ITEMS[@]} -eq 0 ] && echo 'empty'
    "
    [[ "$output" =~ "empty" ]]
}

@test "queue: add and list items" {
    run bash -c "
        source '$PROJECT_ROOT/lib/config.sh'
        source '$PROJECT_ROOT/lib/queue.sh'
        source '$PROJECT_ROOT/lib/core.sh'
        CONFIG_DIR='$CONFIG_DIR'
        QUEUE_FILE='$QUEUE_FILE'
        queue_init
        queue_add 'test-mod' 'test job description' '-i input.mp4'
        echo \"count=\${#QUEUE_ITEMS[@]}\"
    "
    [[ "$output" =~ "count=1" ]]
}

@test "queue: save and load from file" {
    run bash -c "
        source '$PROJECT_ROOT/lib/config.sh'
        source '$PROJECT_ROOT/lib/queue.sh'
        source '$PROJECT_ROOT/lib/core.sh'
        CONFIG_DIR='$CONFIG_DIR'
        QUEUE_FILE='$QUEUE_FILE'
        queue_init
        queue_add 'mod1' 'job one' '-i a.mp4'
        queue_add 'mod2' 'job two' '-i b.mp4'
        QUEUE_ITEMS=()
        queue_load_from_file
        echo \"count=\${#QUEUE_ITEMS[@]}\"
    "
    [[ "$output" =~ "count=2" ]]
}
