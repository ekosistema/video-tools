# Changelog

## 3.0.0 — 2026-11-29

Everything below is new since 2.1.0, the last published release. It was prepared in two waves (first
the groundwork at the end of this section, then the rework above it) and ships as one version.

### Fixed
- `speed`: audio tempo was inverted and the filtergraph invalid when the clip had audio; factors outside 0.5-2.0 now chain `atempo` stages. No longer needs `bc`.
- Failures now propagate: every module exits non-zero if any file failed (queue, `run-job` and scripts can rely on it).
- Progress bar no longer stops early or fails on platforms where a FIFO cannot be opened; ffmpeg errors are shown instead of swallowed.
- `watch` no longer re-processes its own output in an endless loop and waits for files to finish copying.
- `merge`/`randomize`: file names containing `'` are escaped in the concat list.
- `resize` with only `-w` or only `-h` produced an invalid filter; it now keeps the aspect ratio.
- JSON output escapes quotes, backslashes and control characters.
- `--pipe` now keeps stdout clean: progress messages go to stderr, so stdout carries only the output path and `video-tools --pipe trim ... | video-tools --pipe compress ...` really chains (before, the first INFO line was read as the file name).

### Added (new commands and options)
- `info`: readable codec, resolution, frame rate, duration, audio and size (`--json` for scripts).
- `gif`: video or segment to an optimized animated GIF (global palette) or WebP.
- `rotate`: 90/180/270 degrees, horizontal or vertical flip.
- `watermark`: logo overlay with position, size relative to the video and opacity.
- `subtitles`: add an .srt/.vtt/.ass as a selectable track (no re-encode) or burn it into the picture.
- `normalize-audio`: EBU R128 loudness normalization in two passes; the video stream is copied.
- `remove-silence`: cuts silent sections out of audio and picture, keeping them in sync.
- `merge --reencode` normalizes size, frame rate and codecs so any mix of videos can be merged; without it, incompatible inputs are detected and explained instead of producing a broken file.
- `trim --reencode` for frame-exact cuts; `compress --profile web|whatsapp|discord|archive`; `split --by-size` and `split --scenes`.
- Global `-r`/`--recursive` to process sub-folders; `doctor` also checks libass, loudnorm and libwebp.

### Added
- `video-tools doctor`: checks bash, ffmpeg/ffprobe, encoders (libx264, libx265, aac), the vidstab filter, `shuf`/`gshuf`, `inotifywait` and the config directory, and prints how to install what is missing.
- `video-tools history --rerun N` replays an entry exactly (arguments are stored unambiguously); `history --clear`.
- `video-tools preset run <name> <command> [args]` applies a saved preset.
- Global `--force` and `--out-dir DIR`; `--input`/`--output` aliases for every command.
- Friendly values: times like `1m30s`/`2h`, sizes like `500K`/`1.5G`.
- Every successful operation prints a summary: output size, change versus the input and time spent (also in `--json`).
- Progress bar with speed and ETA; on non-terminals it prints one plain line every 10%.
- Common ffmpeg failures come with a hint (missing encoder or filter, corrupt input, full disk, incompatible merge inputs).

### Changed (UX)
- An explicit output that already exists is no longer overwritten silently: confirm interactively or pass `--force`.
- Colors are disabled automatically when output is not a terminal, with `TERM=dumb`, and with the `NO_COLOR` convention.
- `--quiet` now really hides info/success/warning messages.
- Fixed: presets lost arguments such as `-e` or `-n` (`echo` swallowed them).

### Menu fixes
- **Configuration is editable in the menu**: output folder, parallel jobs, default quality, H.265 preference and GPU encoding, with explanations, validation, a pick-from-a-list for the choices, a reset option, and the saved defaults offered by the tools of the same session (compress asks with your CRF and H.265 preference as defaults). Saving no longer writes an environment override into the file.
- **Merge asks instead of refusing**: when the clips differ and a person is at the keyboard (the menu, or a terminal), it shows what differs and offers to re-encode; scripts and pipes still get the error with the `--reencode` hint.
- **Backspace no longer wipes the prompt** on the path prompt: it was handed to readline as plain text, so readline redrew the line over it. All menu prompts now go through readline with the colour codes marked as zero-width, and editing keys work.
- A session left open during an upgrade now says "please restart it" instead of failing with `vt_venc: command not found` (modules are re-read from disk, the libraries are not): a library API check in every module.

### GPU encoding
- GPU encoding is **automatic by default** (`--hwaccel auto`; also `off|nvenc|videotoolbox|qsv`, `config set hwaccel ...`, `VIDEO_TOOLS_HWACCEL`). It moves the video encoder to the GPU for `compress`, `convert-prores`, `speed`, `rotate`, `watermark`, `subtitles --burn`, `merge --reencode`, `trim --reencode`, `remove-silence` and `split --scenes`.
- The hardware is probed with a real 0.2 s encode (a listed encoder is not proof). `auto` is decided lazily, the first time an encoder is needed (about 0.5 s with NVENC, once per run, shared with parallel workers through a temp file): commands that never re-encode pay nothing. Without a usable GPU `auto` falls back to the CPU silently, or with a message when it was asked for explicitly; an explicit kind that does not work stops with a clear error.
- Quality is mapped from the CRF (NVENC `-cq` = crf + 2, calibrated with SSIM measurements). NVENC tested on an RTX 4060 Ti: about 2x faster for H.264 and 4.5x for H.265 on 1080p; VideoToolbox and QSV are implemented but untested.
- `doctor` reports which hardware encoders are usable; `--hwaccel` is stored in the history.

### Fixed after review
- Default output names are now unique: same-named files from different folders (recursive runs into one `--out-dir`, also in parallel) no longer overwrite each other.
- `merge -o` follows the same overwrite policy as every other command (refuses without `--force`, also for the single-input copy). The check is a shared helper.
- The overwrite switch is `VT_FORCE`, reset at start, so a `FORCE=1` in the environment can no longer disable the protection (same for `VT_RECURSIVE` and the merge `--reencode` flag).
- `history --rerun` replays the global flags (`--force`, `--out-dir`, `--parallel`, `-r`) together with the command.
- File names containing `%` work in `split` and `thumbnail --count`.
- `watermark --opacity` rejects values below 0.1, as documented.
- `config set <key> ""` and `config unset <key>` clear a saved value.

### Removed
- The Homebrew formula (`contrib/homebrew`) and the release script's `--formula-sha` option: the formula could not be installed without a separate tap, so it only added a file to keep in sync. macOS users install the dependencies with Homebrew (`brew install ffmpeg coreutils bash`) and the tool with `./install.sh`, as before.

### Tooling and tests
- `scripts/release.sh` prepares a release (version bump, dated changelog, supported-versions table, commit, tag, tarball and checksums).
- Test suite: regression tests for `watch`, a hostile-file-name sweep over the modules, release script tests, one `test_module_<name>.bats` per module; tests never write to the developer's real config directory and use portable shell (they also run on macOS).
- `watch` validates its command at start instead of failing when the first file arrives; `merge` refuses file names containing a newline (the concat list cannot express them).
- CI runs the suite with a JUnit report, on macOS with Homebrew's bash; ShellCheck is reported but not blocking yet.

### Interactive menu
- New look shared with CeleroLab's other tools: double-line cyan banner with the version, magenta group headings (Cut & Join, Convert & Compress, Audio, Effects & Finishing, Inspect, Session), cyan keys, two columns on wide terminals, dim footer with the CeleroLab credit and a thank-you line on exit. New modules show up automatically (under "MORE" until grouped).
- Every tool opens on its own titled screen with a one-line description; History, Configuration and Doctor have screens too (`d` runs `doctor`).
- Batch queue: "Add a job" now works (it used to do nothing) and the menu follows the same style.
- Closed stdin no longer loops forever: the menu exits with an explanation.
- `VIDEO_TOOLS_COLOR=always|never` forces or disables colour (`NO_COLOR` still wins).

### Site and distribution
- The landing page is generated from the repository: version from `VERSION`, command table and menu from the modules, test count from the suite. It was stale (v3.0.0, six modules, "35 tests").
- The module table follows the order of the real menu (read from `TUI_GROUPS` in `lib/tui.sh`; `npm run check` and a test fail if they diverge). The terminal mock-up of the menu was dropped from the page because it could not look like the real thing; the usage section shows real commands instead.
- No third-party requests: fonts are the system stacks, icons are inlined SVG (no unpkg/lucide at runtime, no Google Fonts), CSP restricted to `'self'` and also served as a `_headers` file for Cloudflare Pages.
- Accessibility: skip link, tab roles with roving tabindex, visible copy buttons on touch and keyboard, higher-contrast text, table headers.
- Scroll spy and navbar use IntersectionObserver; OS detection uses `userAgentData`.
- Canonical URL, `og:url`, `robots.txt` and `sitemap.xml` come from `SITE_URL` and are omitted when it is not set.
- Minimal, reproducible dependencies (lockfile committed); `.github/workflows/site.yml` builds and checks the page on pull requests. Deployed by Cloudflare Pages (see `html/README.md`).
- Scripts use `#!/usr/bin/env bash` so a Homebrew bash is found on macOS;

### Security
- Removed `eval` from the queue and parallel runner; arguments travel as arrays.
- The config file is parsed, not sourced; values are validated; environment variables override the file.
- Preset names are restricted (no path traversal); options are validated before reaching ffmpeg filters; outputs equal to inputs are refused; paths starting with `-` are neutralised.
- `install.sh` never overwrites a non-symlink; adds `--prefix`, `--yes`, `--uninstall`.

### Changed
- All modules share `lib/module_common.sh`: one ffmpeg entry point (`run_ffmpeg`) and one file/folder runner (`vt_run_inputs`). Module files are about half the size.
- `--dry-run`, `--parallel N`, history, `output-dir`, `crf` and `prefer-h265` config values now actually work in every module.
- Outputs are written to a temporary `.vt-part` file and renamed on success: an interrupted run never leaves a truncated file, and a failed run never destroys an existing one.
- Folder mode matches extensions case-insensitively and includes `webm` and `m4v`; `extract-audio` and `remove-audio` save next to the originals like every other module.
- `compress`: `-pix_fmt yuv420p`, `+faststart`, `hvc1` tag for H.265, audio bitrate subtracted from `--target-size`, new `--no-h265`.
- Startup is about six times faster (single grep for module discovery).
- Requires bash 4.3 or newer (checked at startup); the version comes from the `VERSION` file.

### First wave: modules, libraries and automation

7 new modules, 4 new libraries, an interface overhaul and automation capabilities. The sections above rework
and extend all of it.

### New modules (first wave)
- **Trim** (`video-tools trim`): Cut a specific segment by start/end time
- **Speed** (`video-tools speed`): Slow-motion or fast-forward (0.1x–10x)
- **Compress** (`video-tools compress`): Transcode with CRF quality or target file size
- **Crop** (`video-tools crop`): Crop to exact pixel dimensions
- **Resize** (`video-tools resize`): Scale to width/height with optional keep-aspect-ratio
- **Stabilize** (`video-tools stabilize`): 2-pass deshake with vidstab
- **Thumbnail** (`video-tools thumbnail`): Extract frame(s) as JPEG/PNG at a given timestamp

### New libraries (first wave)
- **lib/progress.sh**: Real-time progress bar parsing ffmpeg output
- **lib/config.sh**: `~/.config/video-tools/config` for persistent defaults
- **lib/parallel.sh**: Run N ffmpeg jobs simultaneously
- **lib/queue.sh**: Batch queue in the interactive menu

### CLI improvements (first wave)
- `--json`: Machine-readable JSON output on stdout for scripting
- `--pipe`: Chain commands — `video-tools trim -i in.mp4 -s 10 -e 60 --pipe | video-tools compress -q 23`
- `--parallel N`: Process N files concurrently (default: CPU count)
- `video-tools watch <command>`: Watch a directory and auto-process new files
- `video-tools run-job <file.yaml>`: Execute multi-step job files
- `video-tools preset (save|load|list|delete)`: Save/load flag presets

### Interactive menu (first wave)
- New interactive file browser with numbered listing and `/` filter
- Batch queue: queue multiple operations and run them in sequence
- Preset loading from within the TUI
- Recent operations history (`~/.config/video-tools/history`)

### Distribution (first wave)
- Bash and Zsh shell completions (auto-installed)

### Testing (first wave)
- 14 new test suites covering all modules, JSON output, config, queue, parallel, and completions

---

A complete rewrite of the interface and a big quality push.

### What changed for you

- **New commands**: `video-tools split`, `video-tools merge`, etc. No more digging into `modules/`.
- **Better menu**: Clean layout, bold titles, dim descriptions. Press `q` or `0` to quit.
- **Same old tricks work**: `./modules/split.sh -i video.mp4` still works.

### What we fixed

- **Merge works now**: Relative paths (`-i .`) won't crash anymore.
- **Glitch effect (randomize)**: Uses safe temp files now, no more name collisions.
- **macOS fixed**: No more crashes on `${ext,,}` or `date +%N`. The ProRes and Randomize modules now work properly.
- **Better error catching**: ffmpeg failures are caught in batch mode. Won't silently skip errors.
- **`-t 0` rejected**: Can't split into zero-second segments anymore.
- **Temp files cleaned up**: Ctrl+C won't leave garbage on disk.

### What's new

- `--help`, `--version`, `--verbose`, `--quiet`, `--no-color`, `--dry-run`
- `--no-color` and `NO_COLOR` env var for color-blind friendly terminals
- Merge accepts multiple files: `video-tools merge -i file1.mp4 -i file2.mp4 -o out.mp4`
- Pause after each operation so you can read the output before the menu comes back
- `press ENTER to continue` between operations
- 35 automated tests

---

## 2.1.0

- Hybrid CLI/TUI interface.
- Batch processing for all modules.
- Initial modular architecture.
- Cross-platform support (Linux, macOS, WSL).

## 2.0.0

- Initial public release.
