#!/usr/bin/env bash
# ==============================================================================
# Video Tools — release helper
# Copyright (C) 2025 CeleroLab
#
# Prepare a release locally (nothing is pushed):
#   scripts/release.sh 3.1.0              bump, commit, tag and build the tarball + checksums
#   scripts/release.sh 3.1.0 --dry-run    check everything and show what would change
#   scripts/release.sh 3.1.0 --skip-tests do not run the test suite first
#   scripts/release.sh 3.1.0 --no-tag     bump and commit only
#
# Before running, CHANGELOG.md must contain a section titled "## <version> — Unreleased".
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

die() { echo "[release] ERROR: $*" >&2; exit 1; }
info() { echo "[release] $*"; }

usage() {
    sed -n '6,/^# Before running/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | cut -d' ' -f1
    else
        shasum -a 256 "$1" | cut -d' ' -f1
    fi
}

valid_version() { [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; }

# newer_than <a> <b>: success when a > b
newer_than() {
    [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$1" ]
}

# -- release ------------------------------------------------------------------------

release() {
    local version="$1" dry_run="$2" skip_tests="$3" no_tag="$4"
    valid_version "$version" || die "Version must look like 1.2.3 (got '$version')"

    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "Not inside a git repository"
    local current
    current="$(tr -d '[:space:]' < VERSION)"
    newer_than "$version" "$current" || die "Version $version must be newer than the current $current"
    git rev-parse -q --verify "refs/tags/v${version}" >/dev/null && die "Tag v${version} already exists"
    [ -z "$(git status --porcelain)" ] || die "The working tree is not clean: commit or stash your changes first"
    grep -qF "## ${version} — Unreleased" CHANGELOG.md \
        || die "CHANGELOG.md has no section titled '## ${version} — Unreleased'"

    local major minor today
    major="${version%%.*}"
    minor="${version#*.}"; minor="${minor%%.*}"
    today="$(date +%Y-%m-%d)"

    if [ "$skip_tests" != "1" ] && [ "$dry_run" != "1" ]; then
        command -v bats >/dev/null 2>&1 || die "bats is required to run the tests (or pass --skip-tests)"
        info "Running the test suite..."
        bats tests/bats || die "Tests failed: nothing was changed"
    fi

    if [ "$dry_run" = "1" ]; then
        info "Dry run: $current -> $version"
        info "  VERSION                 $version"
        info "  CHANGELOG.md            '## ${version} — Unreleased' -> '## ${version} — ${today}'"
        info "  SECURITY.md             supported versions -> ${major}.${minor}.x"
        info "  git commit 'Release v${version}'$([ "$no_tag" = "1" ] || echo " + tag v${version} + release/ tarball and SHA256SUMS")"
        return 0
    fi

    printf '%s\n' "$version" > VERSION
    sed -i.bak "s/^## ${version//./\\.} — Unreleased/## ${version} — ${today}/" CHANGELOG.md && rm -f CHANGELOG.md.bak
    if [ -f SECURITY.md ]; then
        sed -i.bak -e "/✅/s/^| [^|]*|/| ${major}.${minor}.x   |/" -e "/❌/s/^| [^|]*|/| < ${major}.${minor}   |/" SECURITY.md && rm -f SECURITY.md.bak
    fi

    git add VERSION CHANGELOG.md
    [ -f SECURITY.md ] && git add SECURITY.md
    git commit -q -m "Release v${version}"
    info "Committed: Release v${version}"

    if [ "$no_tag" != "1" ]; then
        git tag -a "v${version}" -m "Video Tools ${version}"
        info "Tagged v${version}"
        mkdir -p release
        git archive --format=tar.gz --prefix="video-tools-${version}/" -o "release/video-tools-${version}.tar.gz" "v${version}"
        ( cd release && echo "$(sha256_of "video-tools-${version}.tar.gz")  video-tools-${version}.tar.gz" > SHA256SUMS )
        info "Built release/video-tools-${version}.tar.gz and release/SHA256SUMS"
    fi

    info "Next steps:"
    info "  git push origin HEAD && git push origin v${version}"
    info "  attach release/video-tools-${version}.tar.gz and release/SHA256SUMS to the GitHub release"
}

# -- argument parsing ----------------------------------------------------------------

version="" dry_run=0 skip_tests=0 no_tag=0
while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --dry-run) dry_run=1 ;;
        --skip-tests) skip_tests=1 ;;
        --no-tag) no_tag=1 ;;
        -*) die "Unknown option: $1 (see --help)" ;;
        *) [ -z "$version" ] || die "Only one version can be given"; version="$1" ;;
    esac
    shift
done

[ -n "$version" ] || { usage; exit 2; }

release "$version" "$dry_run" "$skip_tests" "$no_tag"
