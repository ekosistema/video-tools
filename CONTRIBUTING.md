# Contributing to Video Tools

Thanks for helping. By taking part you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md). Found a bug or have an idea? Open an [issue](https://github.com/ekosistema/video-tools/issues/new/choose) first for anything bigger than a small fix. Security problems go through [SECURITY.md](SECURITY.md), never a public issue.

## Project Structure

```
video-tools/
├── bin/
│   └── video-tools          # Main entry point (subcommand router)
├── lib/
│   ├── core.sh              # Colors, logging, JSON, environment detection, failure counter
│   ├── utils.sh             # Path helpers, user input, input validation
│   ├── module_common.sh     # Shared module helpers: run_ffmpeg, vt_run_inputs, temp files
│   ├── config.sh            # Config file, presets, history
│   ├── progress.sh          # ffmpeg progress bar
│   ├── parallel.sh          # --parallel worker pool (no eval)
│   └── queue.sh             # Batch queue
├── modules/                 # One file per command (split, merge, trim, compress, ...)
│   └── _template.sh         # Template for new modules
├── tests/
│   ├── bats/                # Bats test files
│   ├── fixtures/            # Test data
│   └── helpers.bash         # Shared test helpers
├── VERSION                  # Current version
├── CHANGELOG.md
├── CONTRIBUTING.md
├── CODE_OF_CONDUCT.md
├── SUPPORT.md
└── SECURITY.md
```

## Development Setup

```bash
git clone https://github.com/ekosistema/video-tools.git
cd video-tools
bin/video-tools doctor     # checks bash and ffmpeg
```

No build step required — it's pure Bash.

## Code Conventions

### Style
- `#!/usr/bin/env bash` shebang. Bash 4.3+ is required (associative arrays, namerefs, `wait -n`); on macOS run `brew install bash`.
- Everything in the repo (comments, messages, test names) is written in English.
- Functions: `function name() { ... }` with 2-space indentation.
- Variables: lowercase with underscores for locals, UPPERCASE for exports.
- Quote all expansions: `"$var"` not `$var`.

### Module Contract
Every module must define:

| Variable / Function | Required | Purpose |
|---------------------|----------|---------|
| `MODULE_NAME` | Yes | Display name in menu |
| `MODULE_DESCRIPTION` | Yes | One-line description |
| `MODULE_COMMAND` | Yes | kebab-case subcommand name |
| `usage()` | Yes | Help text |
| `<name>_single_file()` | Yes | Per-file logic: `<input> <output-or-empty> [options...]`, returns non-zero on failure |
| `run_batch_process()` | Yes | Validates options, then calls `vt_run_inputs` |
| `module_run()` | Yes | Interactive mode entry |
| `module_run_args()` | Yes | CLI arg parser (headless); ends with `vt_status` |

A new module appears in the interactive menu by itself (under "MORE"). To place it in a group, add its
`MODULE_COMMAND` to `TUI_GROUPS` in `lib/tui.sh`. Keep the menu's look consistent with CeleroLab's other
tools: use the `tui_*` helpers (`tui_box`, `tui_item`, `tui_heading`) instead of printing raw colours.

Never hard-code `-c:v libx264`: take the video encoder from `$(vt_venc h264 <crf> <preset>)` (or `h265`, with an optional
bitrate) so `--hwaccel` works for your module too. Its output has no spaces inside values and is expanded unquoted on purpose.

Do not call `ffmpeg` directly: use `run_ffmpeg` (see `modules/_template.sh`). It gives every
module `--dry-run`, the progress bar, atomic output (temp file renamed on success), readable
error messages, and history for free. `vt_run_inputs` gives file/folder handling,
case-insensitive extensions, `--parallel` and failure counting.

### Path Handling
- Always call `absolutize_path()` on user-provided paths before passing to `ffmpeg -f concat`.
- Always call `fix_path_for_wsl()` on paths for cross-platform compatibility.
- Use `vt_mktemp` / `vt_mktemp -d` (result in `$REPLY`) for temporary files: they are removed on exit, Ctrl+C and errors.
- Never build shell strings from user input and never use `eval`; pass arguments as arrays.

### Error Handling
- Check `run_ffmpeg` with `if ! run_ffmpeg ...; then log_error ...; return 1; fi`.
- Use `log_error()` for errors (writes to stderr), `log_info()` for progress.
- Use `die()` for fatal errors (exits 1), only for bad options, never for a single failed file.
- Validate every option before it reaches an ffmpeg filter: `require_uint`, `require_time`, `require_choice` (lib/utils.sh).

## Testing

### Prerequisites
```bash
npm install -g bats
```

### Running Tests
```bash
bats tests/bats/
```

### Writing Tests
- Place tests in `tests/bats/test_<module>.bats`.
- Use `load "helpers"` to import shared setup.
- Test function logic directly via `bash -c` sourcing libs (not via script invocation).

## Pull Request Process

1. Run `bats tests/bats/` and ensure all tests pass.
2. Run `bash -n` on all modified files (syntax check), and `shellcheck` if you have it.
3. Update `CHANGELOG.md` with your changes.
4. Open a PR; the template lists the checklist. Describe the change and its motivation.

## Releasing

```bash
# 1. Add "## X.Y.Z — Unreleased" to CHANGELOG.md with the notes, commit it
scripts/release.sh X.Y.Z --dry-run     # check and preview
scripts/release.sh X.Y.Z               # runs the tests, bumps VERSION/CHANGELOG/SECURITY, commits, tags,
                                       # builds release/video-tools-X.Y.Z.tar.gz and release/SHA256SUMS
git push origin HEAD && git push origin vX.Y.Z
```

Nothing is pushed by the script. Attach the two files in `release/` to the GitHub release.

## Test suite notes

- Tests must never touch the real `~/.config/video-tools`: `tests/bats/helpers.bash` points `XDG_CONFIG_HOME` at the test's temp dir.
- Integration tests generate their clips with `ffmpeg -f lavfi` and skip themselves when ffmpeg is missing.
- `test_hostile_names.bats` runs file names with spaces, `$()`, backticks, quotes and `-` prefixes through the modules; add a module to it when you add one that writes files.
- CI runs the suite serially and uploads a JUnit report. Keep tests independent of each other and of the working directory (each has its own `BATS_TEST_TMPDIR`) so `--jobs` can be switched on later.
- Use portable shell in tests (no GNU-only `sed -i` without a suffix or `0,/re/` addresses): the suite also runs on macOS.
- One `test_module_<name>.bats` per module; options that span modules go in `test_options.bats`.

## Library API guard

`VT_LIB_API` (in `lib/module_common.sh`) is checked by the header of every module. A `video-tools` session that stays open while you
update the code keeps the old libraries in memory but re-reads `modules/*.sh` from disk, which used to end in "command not found".
When a module starts to need something new in the libraries, raise `VT_LIB_API` and the number in the module headers
(`[ "${VT_LIB_API:-0}" -ge N ]`): stale sessions then stop with "please restart it".
