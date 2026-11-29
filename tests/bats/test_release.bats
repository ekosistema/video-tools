# scripts/release.sh, exercised in a throw-away clone so no real tag or commit is created.

setup() {
    load "helpers"
    command -v git >/dev/null || skip "git not available"
    R="$BATS_TEST_TMPDIR/clone"
    git clone -q --local --no-hardlinks "$PROJECT_ROOT" "$R"
    cd "$R"
    git config user.name "Test"
    git config user.email "test@example.com"
    git config commit.gpgsign false
    # Use the script under test even if it is not committed yet
    mkdir -p scripts
    cp "$PROJECT_ROOT/scripts/release.sh" scripts/release.sh
    chmod +x scripts/release.sh
    # A release needs an Unreleased section for the new version
    { printf '# Changelog\n\n## 9.1.0 — Unreleased\n\n- Test entry\n'; tail -n +2 CHANGELOG.md; } > CHANGELOG.new
    mv CHANGELOG.new CHANGELOG.md
    git add -A
    git commit -q -m "test setup"
}

release() { bash scripts/release.sh "$@"; }

@test "release: rejects malformed, old and repeated versions" {
    run release abc --skip-tests
    [ "$status" -ne 0 ]
    run release 1.0.0 --skip-tests
    [ "$status" -ne 0 ]
    [[ "$output" == *"must be newer"* ]]
    run release "$(cat VERSION)" --skip-tests
    [ "$status" -ne 0 ]
}

@test "release: refuses when there is no Unreleased section for the version" {
    run release 9.2.0 --skip-tests
    [ "$status" -ne 0 ]
    [[ "$output" == *"Unreleased"* ]]
}

@test "release: refuses a dirty working tree" {
    echo "x" >> README.md
    run release 9.1.0 --skip-tests
    [ "$status" -ne 0 ]
    [[ "$output" == *"not clean"* ]]
}

@test "release: refuses when the tag already exists" {
    git tag v9.1.0
    run release 9.1.0 --skip-tests
    [ "$status" -ne 0 ]
    [[ "$output" == *"already exists"* ]]
}

@test "release: --dry-run explains the changes and touches nothing" {
    before=$(git rev-parse HEAD)
    run release 9.1.0 --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"CHANGELOG.md"* ]]
    [ "$(git rev-parse HEAD)" = "$before" ]
    [ "$(cat VERSION)" != "9.1.0" ]
    [ -z "$(git status --porcelain)" ]
}

@test "release: bumps every file, commits, tags and builds the tarball with its checksum" {
    run release 9.1.0 --skip-tests
    [ "$status" -eq 0 ]

    [ "$(cat VERSION)" = "9.1.0" ]
    grep -q "^## 9.1.0 — $(date +%Y-%m-%d)" CHANGELOG.md
    ! grep -q "9.1.0 — Unreleased" CHANGELOG.md
    grep -q "| 9.1.x " SECURITY.md
    grep -q "| < 9.1 " SECURITY.md

    [ "$(git log -1 --format=%s)" = "Release v9.1.0" ]
    [ "$(git cat-file -t v9.1.0)" = "tag" ]
    # the only thing left over is the (git-ignored in the real repo) release/ folder
    [ -z "$(git status --porcelain | grep -v '^?? release/')" ]
    grep -qx 'release/' "$PROJECT_ROOT/.gitignore"

    [ -s release/video-tools-9.1.0.tar.gz ]
    expected=$(cd release && (sha256sum video-tools-9.1.0.tar.gz 2>/dev/null || shasum -a 256 video-tools-9.1.0.tar.gz) | cut -d' ' -f1)
    grep -q "$expected" release/SHA256SUMS
    tar -tzf release/video-tools-9.1.0.tar.gz | grep -q "video-tools-9.1.0/bin/video-tools"
}

@test "release: --no-tag commits without tagging or building artifacts" {
    run release 9.1.0 --skip-tests --no-tag
    [ "$status" -eq 0 ]
    [ "$(git log -1 --format=%s)" = "Release v9.1.0" ]
    ! git rev-parse -q --verify refs/tags/v9.1.0
    [ ! -e release ]
}

@test "release: only the version files change (no package-manager files to keep in sync)" {
    run release 9.1.0 --skip-tests --no-tag
    [ "$status" -eq 0 ]
    changed=$(git show --name-only --format= HEAD | sort | tr '\n' ' ')
    [ "$changed" = "CHANGELOG.md SECURITY.md VERSION " ]
}

@test "release: the old Homebrew option is gone" {
    run release --formula-sha 9.1.0
    [ "$status" -ne 0 ]
    [[ "$output" == *"Unknown option"* ]]
}

@test "release: --help documents the commands" {
    run release --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"--dry-run"* ]]
    [[ "$output" == *"--no-tag"* ]]
    [[ "$output" != *"formula"* ]]
}
