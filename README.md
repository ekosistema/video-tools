<div align="center">

# 🎬 Video Tools

**FFmpeg without the headache.** Twenty video and audio tools behind one command or one friendly menu.

[![Version](https://img.shields.io/badge/version-3.0.0-0ea5e9?style=for-the-badge)](CHANGELOG.md)
[![License: MIT](https://img.shields.io/badge/license-MIT-22c55e?style=for-the-badge)](LICENSE)
[![Pure Bash](https://img.shields.io/badge/pure-Bash%204.3%2B-4EAA25?style=for-the-badge&logo=gnubash&logoColor=white)](#-install)
[![Powered by FFmpeg](https://img.shields.io/badge/powered%20by-FFmpeg-007808?style=for-the-badge&logo=ffmpeg&logoColor=white)](https://ffmpeg.org)

![Platforms](https://img.shields.io/badge/Linux%20%C2%B7%20macOS%20%C2%B7%20WSL-555555?style=flat-square&logo=linux&logoColor=white)
![GPU](https://img.shields.io/badge/GPU-NVENC%20%C2%B7%20VideoToolbox%20%C2%B7%20QSV-76b900?style=flat-square&logo=nvidia&logoColor=white)
![Tests](https://img.shields.io/badge/tests-264%20bats-00AA00?style=flat-square)
![PRs welcome](https://img.shields.io/badge/PRs-welcome-8A2BE2?style=flat-square)

[Install](#-install) · [Quick start](#-quick-start) · [The menu](#-the-interactive-menu) · [All commands](#-all-20-commands) · [Power features](#-power-features) · [Configuration](#-configuration) · [Contributing](#-contributing)

</div>

---

## ✨ What is it?

Video Tools wraps `ffmpeg` in sensible defaults so everyday jobs take one short command (or a few key presses in a menu) instead of a page of flags. Trim a clip, shrink a video for WhatsApp, make a GIF, fix the volume of an interview, burn in subtitles, or do any of those to a whole folder at once.

It is a small, readable set of Bash scripts. No daemon, no database, nothing to compile. The only things it needs are `bash` 4.3+ and `ffmpeg`.

**The same job, with and without:**

```bash
# Plain ffmpeg: shrink a video for the web
ffmpeg -i holiday.mov -c:v libx264 -crf 28 -preset medium -pix_fmt yuv420p \
       -c:a aac -b:a 128k -movflags +faststart holiday_small.mp4

# Video Tools
video-tools compress -i holiday.mov -q 28
```

## 🌟 Why you will like it

| | |
|---|---|
| 🧭 **Two ways to work** | A guided **interactive menu** when you are exploring, short **commands** when you are scripting. Same tool. |
| 📁 **Folders, not just files** | Every command accepts a folder. Add `--parallel 4` to use more cores, `-r` to include sub-folders. |
| 🛡️ **Safe by default** | Results are written to a temporary file and renamed when done, so a crash never leaves a broken video. Nothing is overwritten unless you say `--force`. |
| 🔍 **See before you run** | `--dry-run` prints the exact `ffmpeg` command. Errors come with a hint, not a wall of text. |
| ⚡ **GPU encoding, automatic** | Uses NVENC, VideoToolbox or Quick Sync when your machine has one that works, the CPU otherwise. |
| 🤖 **Script friendly** | Real exit codes, `--json` results, chainable `--pipe`, saved presets and a replayable history. |
| 🧩 **Easy to extend** | A new tool is one small file. The template gives you dry-run, progress, parallel runs and safe output for free. |

---

## 📦 Install

```bash
git clone https://github.com/ekosistema/video-tools.git
cd video-tools
./install.sh
video-tools doctor     # checks your setup and tells you what is missing
```

`install.sh` links `video-tools` into `~/bin` (or any folder with `--prefix DIR`). Use `--yes` to accept the defaults and `--uninstall` to remove it.

**What you need first**

| | Linux / WSL (Ubuntu, Debian) | macOS (Homebrew) |
|---|---|---|
| ffmpeg | `sudo apt install ffmpeg` | `brew install ffmpeg` |
| bash 4.3+ | already there | `brew install bash` (macOS ships 3.2) |
| coreutils | already there | `brew install coreutils` (for `gshuf`) |
| inotify-tools *(optional)* | `sudo apt install inotify-tools` (instant `watch`) | not needed |

> 🪟 **Windows:** use [WSL](https://learn.microsoft.com/windows/wsl/) with Ubuntu. Native Windows is not supported.

---

## 🚀 Quick start

```bash
video-tools                                     # open the interactive menu

video-tools trim     -i clip.mp4 -s 1m30s -e 2m           # cut a segment
video-tools compress -i clip.mp4 --profile whatsapp       # small enough to send
video-tools gif      -i clip.mp4 -s 5 -e 9 -o demo.gif    # make a GIF
video-tools normalize-audio -i interview.mp4              # even out the volume
video-tools info     -i clip.mp4                          # what is inside this file?
```

Add `--dry-run` to any of them to see what would happen without doing it.

---

## 💻 The interactive menu

Run `video-tools` with no arguments:

```
╔══════════════════════════════════════════════════════════════╗
║                      Video Tools v3.0.0                      ║
║           Modular FFmpeg toolkit for the terminal            ║
╚══════════════════════════════════════════════════════════════╝

  CUT & JOIN
   1)  Trim Video                  3)  Merge Videos
   2)  Split Video

  CONVERT & COMPRESS
   4)  Compress Video              8)  Crop Video
   5)  Convert ProRes to MP4       9)  Rotate / Flip
   6)  Animated GIF / WebP        10)  Change Speed
   7)  Resize Video

  AUDIO
  11)  Extract Audio              13)  Normalize Audio
  12)  Remove Audio               14)  Remove Silence

  EFFECTS & FINISHING
  15)  Stabilize Video            18)  Generate Thumbnail
  16)  Watermark                  19)  Randomize Video
  17)  Subtitles

  INSPECT
  20)  Media Info

  SESSION
   b)  Batch queue                 c)  Configuration
   h)  History                     d)  Doctor
   0)  Exit

  ─────────────────────────────────────────────────────
  Maintained by CeleroLab — https://celerolab.com

  Choice [1-20, B, H, C, D, 0] ›
```

- Pick a number: the tool asks for a file or folder (**Tab** completes paths) and the few options it needs, then runs.
- **Configuration (`c`)** lets you change the saved defaults without leaving the menu: output folder, parallel jobs, default quality, H.265 preference and GPU encoding. Every value is checked before it is saved.
- **Merge** notices when your clips do not match (different size, frame rate or codec) and offers to re-encode them so they can be joined.
- The menu uses two columns on wide terminals and one on narrow ones, and turns colour off for pipes, `NO_COLOR` and `--no-color`.

---

## 🧰 All 20 commands

Every command works on a single file or a whole folder, and accepts `--input` / `--output` as long forms of `-i` / `-o`.

### ✂️ Cut & join

| Command | What it does | Example |
|---|---|---|
| `trim` | Cut a segment. Copies the streams (instant) or `--reencode` for a frame-exact cut. | `video-tools trim -i in.mp4 -s 1m30s -e 2m` |
| `split` | Cut into parts by length, by size or at scene changes. | `video-tools split -i movie.mp4 --by-size 25M` |
| `merge` | Join videos, folders included. `--reencode` mixes any sizes, frame rates and codecs. | `video-tools merge -i a.mov -i b.mkv --reencode -o all.mp4` |

### 🎞️ Convert & compress

| Command | What it does | Example |
|---|---|---|
| `compress` | Shrink by quality (`-q`), by target size, or with a ready-made profile (`web`, `whatsapp`, `discord`, `archive`). | `video-tools compress -i in.mp4 --target-size 25M` |
| `convert-prores` | Apple ProRes `.mov` to a friendly H.264 `.mp4`. | `video-tools convert-prores -i footage/` |
| `gif` | Optimised animated GIF or WebP, from a whole clip or a segment. | `video-tools gif -i in.mp4 --fps 15 --width 480` |
| `resize` | Scale to a width or height, keeping the aspect ratio. | `video-tools resize -i in.mp4 -w 1280` |
| `crop` | Crop to exact pixels, centred by default. | `video-tools crop -i in.mp4 -w 1080 -h 1080` |
| `rotate` | Rotate 90/180/270 degrees or flip horizontally/vertically. | `video-tools rotate -i phone.mp4 -a 90` |
| `speed` | Slow motion or fast forward (0.1x to 10x), audio follows. | `video-tools speed -i in.mp4 -f 2` |

### 🔊 Audio

| Command | What it does | Example |
|---|---|---|
| `extract-audio` | Pull the audio out as WAV. | `video-tools extract-audio -i in.mp4` |
| `remove-audio` | Drop the audio track without re-encoding the video. | `video-tools remove-audio -i in.mp4` |
| `normalize-audio` | Even out loudness to a target (EBU R128, two passes). The video is not touched. | `video-tools normalize-audio -i talk.mp4 --target -16` |
| `remove-silence` | Cut the silent parts, picture and sound stay in sync. | `video-tools remove-silence -i lecture.mp4` |

### 🪄 Effects & finishing

| Command | What it does | Example |
|---|---|---|
| `stabilize` | Smooth shaky footage (two-pass, needs `libvidstab`). | `video-tools stabilize -i shaky.mp4` |
| `watermark` | Overlay a logo: corner, size and opacity. | `video-tools watermark -i in.mp4 -w logo.png --opacity 0.7` |
| `subtitles` | Add an `.srt` as a selectable track, or burn it into the picture. | `video-tools subtitles -i movie.mp4 -s movie.srt --burn` |
| `thumbnail` | Grab a frame, or several evenly spaced ones. | `video-tools thumbnail -i in.mp4 -t 10` |
| `randomize` | Glitch art: shuffle one-second fragments. | `video-tools randomize -i in.mp4` |

### 🔎 Inspect

| Command | What it does | Example |
|---|---|---|
| `info` | Codec, resolution, frame rate, duration, audio and size. Add `--json` for scripts. | `video-tools --json info -i footage/` |

Times can be written `90`, `01:30`, `1m30s` or `2h`; sizes as `500K`, `50M` or `1.5G`. Run `video-tools <command> --help` for every option of a command.

---

## 🔧 Power features

### 🛡️ It will not hurt your files

- Results are written to a hidden temporary file and **renamed only when ffmpeg succeeds**. Ctrl+C or a crash never leaves a half-written video.
- An output that already exists is **never replaced** unless you pass `--force` (in a terminal it asks instead).
- Failures are reported with a hint (missing encoder, damaged file, full disk...) and the command exits with a **non-zero code**, so scripts notice.

### 📚 Batches and parallel work

```bash
video-tools compress -i ~/Videos/raw/ -q 28            # a whole folder
video-tools -r --parallel 4 compress -i ~/Videos/       # sub-folders too, four at a time
video-tools --out-dir ~/Videos/done compress -i raw/    # collect the results in one place
video-tools watch compress -i ./inbox -q 28             # process files as they arrive
```

Default output names never collide, even when several folders hold files with the same name.

### ⚡ GPU encoding

When a command needs to encode video, Video Tools tries your GPU with a short real test and uses it if it works. No GPU, or a broken driver, simply means the CPU is used. Commands that only copy streams never look for a GPU.

```bash
video-tools compress -i in.mp4                 # automatic (the default)
video-tools --hwaccel off compress -i in.mp4   # force the CPU
video-tools --hwaccel nvenc compress -i in.mp4 # insist on NVIDIA, or fail with a clear error
video-tools doctor                             # shows which encoders work on this machine
```

Measured on an RTX 4060 Ti with 30 seconds of 1080p: H.264 in 3.7 s instead of 7.4 s, H.265 in 3.6 s instead of 16.3 s. Quality settings are matched by measurement, but GPU encoders make somewhat larger files at the same quality. NVENC is tested on real hardware; VideoToolbox and Quick Sync are implemented but untested.

### 🤖 Scripting

```bash
video-tools --json info -i clip.mp4                                  # machine-readable result
video-tools --pipe trim -i in.mp4 -s 10 -e 60 | video-tools --pipe compress -q 28   # chain commands
video-tools preset save web -q 28 --h265                             # save options under a name
video-tools preset run web compress -i clip.mp4                      # reuse them
video-tools history                                                  # what you ran recently
video-tools history --rerun 3                                        # run entry 3 again, exactly
```

### 🩺 Doctor

`video-tools doctor` checks bash, ffmpeg and the optional pieces (H.265, stabilisation, subtitles, WebP, GPU encoders, `inotifywait`) and tells you how to install whatever is missing.

---

## 📋 Configuration

Change defaults from the menu (`c`) or the command line. They are stored in `~/.config/video-tools/config`.

```bash
video-tools config show
video-tools config set output-dir ~/Videos/out
video-tools config set crf 26
video-tools config set hwaccel off
video-tools config unset output-dir
```

| Setting | What it controls | Default |
|---|---|---|
| `output-dir` | Where default-named results go | next to each original |
| `parallel` | Files processed at the same time | automatic |
| `crf` | Default quality for `compress` (lower = better, bigger) | 23 |
| `prefer-h265` | Use H.265 in `compress` unless told otherwise | no |
| `hwaccel` | `auto`, `off`, `nvenc`, `videotoolbox`, `qsv` | `auto` |

**Environment variables** override the saved values for one run and are never written to the file:

| Variable | Meaning |
|---|---|
| `VIDEO_TOOLS_OUTPUT_DIR`, `VIDEO_TOOLS_PARALLEL`, `VIDEO_TOOLS_CRF`, `VIDEO_TOOLS_H265`, `VIDEO_TOOLS_HWACCEL` | Same as the settings above |
| `NO_COLOR` | Disable colours (standard convention) |
| `VIDEO_TOOLS_COLOR` | `always` or `never` to force colours on or off |
| `VIDEO_TOOLS_QUIET`, `VIDEO_TOOLS_VERBOSE` | `1` for fewer or more messages |
| `VIDEO_TOOLS_PROGRESS` | `1` to show progress lines even when output is not a terminal |

### Global options

| Flag | Description |
|---|---|
| `-h`, `--help` / `-V`, `--version` | Help and version |
| `-v`, `--verbose` / `-q`, `--quiet` | More or fewer messages |
| `--no-color` | Disable colours |
| `--dry-run` | Print the ffmpeg command instead of running it |
| `--json` | Machine-readable result |
| `--pipe` | Print only the output path, to chain commands |
| `--parallel N` | Process N files of a folder at the same time |
| `-r`, `--recursive` | Include files in sub-folders |
| `--force` | Overwrite an existing output |
| `--out-dir DIR` | Save default-named outputs in DIR |
| `--hwaccel KIND` | `auto` (default), `off`, `nvenc`, `videotoolbox`, `qsv` |

---

## 🧩 Add your own tool

```bash
cp modules/_template.sh modules/my_feature.sh
```

Fill in the name, description and command, and write one function that processes a single file. The menu, `--help`, `--dry-run`, progress bar, parallel runs, safe output and GPU encoding all work without extra code, and the new tool shows up in the menu on its own. [CONTRIBUTING.md](CONTRIBUTING.md) explains the conventions.

---

## 🏗️ How it is organised

```
bin/video-tools        entry point: flags, routing, interactive menu
lib/                   shared code: ffmpeg runner, config, menu, progress, parallel, queue
modules/               one small file per command
completions/           bash and zsh tab completion
scripts/release.sh     version bump, tag, tarball and checksums
html/                  the project website (generated from this repo)
tests/bats/            the test suite
```

**Design choices worth knowing:** modules never call `ffmpeg` directly, they go through one runner that adds dry-run, progress, safe output and error hints for all of them; user input never reaches `eval` or `source`; temporary files are cleaned up on exit, Ctrl+C and errors.

## 🧪 Tests

```bash
npm install -g bats        # or: sudo apt install bats / brew install bats-core
bats tests/bats
```

The suite runs real `ffmpeg` jobs on generated clips and checks the results (durations, codecs, streams, exit codes). It also feeds file names full of spaces, quotes, `$()` and newlines through the tools to make sure none of it is ever executed. Tests that need a GPU run only where one works.

## 🩹 Troubleshooting

| Problem | What to do |
|---|---|
| `video-tools: command not found` | Run `./install.sh`, or add `~/bin` to your `PATH` |
| `video-tools needs bash 4.3 or newer` (macOS) | `brew install bash`, then open a new terminal |
| `gshuf: command not found` (macOS) | `brew install coreutils` |
| `Output already exists` | That file is already there: pick another `-o`, or add `--force` |
| `please restart it` after updating | A menu session that was open during the update: quit and start it again |
| Unknown encoder / filter errors | Run `video-tools doctor`; your ffmpeg build may lack that feature |
| GPU is not used | `video-tools doctor` shows what works; `--hwaccel nvenc` explains why it fails |
| Colours look wrong | Use `--no-color` or `NO_COLOR=1` |

---

## 🤝 Contributing

Bug reports and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first, follow the [Code of Conduct](CODE_OF_CONDUCT.md), keep the test suite green, and report security issues privately as described in [SECURITY.md](SECURITY.md). For help, see [SUPPORT.md](SUPPORT.md). The release history is in [CHANGELOG.md](CHANGELOG.md).

## 📄 License

MIT. See [LICENSE](LICENSE).

---

<div align="center">

Made with ❤️ and ☕ by **[CeleroLab](https://celerolab.com?utm_source=github&utm_medium=readme&utm_campaign=video-tools)**

</div>
