# Resolve project root from bats test dir (tests/bats/ -> project root)
if [ -n "$BATS_TEST_DIRNAME" ]; then
    PROJECT_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
fi

# Never touch the real ~/.config/video-tools (history, presets, queue) from a test.
# Files that need a specific location set their own XDG_CONFIG_HOME after loading this.
export XDG_CONFIG_HOME="${BATS_TEST_TMPDIR:-/tmp}/xdg-default"

# The product default is GPU "auto"; the suite runs on the CPU so results do not depend on the machine.
# Tests that exercise hardware encoding unset this (see test_hwaccel.bats and test_tui.bats).
export VIDEO_TOOLS_HWACCEL=off

setup_libs() {
    source "$PROJECT_ROOT/lib/core.sh"
    source "$PROJECT_ROOT/lib/utils.sh"
    detect_environment
}
