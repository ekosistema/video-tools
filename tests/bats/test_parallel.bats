setup() {
    load "helpers"
    setup_libs
}

@test "parallel: detect_cpu_count returns a number" {
    run bash -c "
        source '$PROJECT_ROOT/lib/parallel.sh'
        count=\$(detect_cpu_count)
        [[ \"\$count\" =~ ^[0-9]+\$ ]] && echo \"count=\$count\"
    "
    [[ "$output" =~ "count=" ]]
}

@test "parallel: run_parallel with no jobs succeeds" {
    run bash -c "
        source '$PROJECT_ROOT/lib/parallel.sh'
        declare -a results
        run_parallel results
        echo 'done'
    "
    [[ "$output" =~ "done" ]]
}

@test "parallel: run_parallel with single job works" {
    run bash -c "
        source '$PROJECT_ROOT/lib/parallel.sh'
        declare -a results
        PARALLEL_JOBS=1
        run_parallel results \"\$(parallel_job echo hello)\"
        echo \"\${results[0]}\"
    "
    [[ "$output" =~ "hello" ]]
}

@test "parallel: jobs run concurrently and report their own exit codes" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/parallel.sh'
        declare -a results
        PARALLEL_JOBS=3
        ok() { return 0; }
        bad() { return 7; }
        run_parallel results \"\$(parallel_job ok)\" \"\$(parallel_job bad)\" \"\$(parallel_job ok)\" 2>/dev/null
        echo \"codes=\${results[0]},\${results[1]},\${results[2]}\"
    "
    [[ "$output" =~ "codes=0,7,0" ]]
}

@test "parallel: arguments are never evaluated as shell code" {
    run bash -c "
        source '$PROJECT_ROOT/lib/core.sh'
        source '$PROJECT_ROOT/lib/parallel.sh'
        declare -a results
        PARALLEL_JOBS=2
        marker='$BATS_TEST_TMPDIR/pwned'
        run_parallel results \"\$(parallel_job echo 'x; touch '\$marker)\" \"\$(parallel_job true)\" >/dev/null 2>&1
        [ ! -e \"\$marker\" ] && echo safe
    "
    [[ "$output" =~ "safe" ]]
}
