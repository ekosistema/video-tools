# Security Policy

## Supported Versions

| Version | Supported |
|---------|-----------|
| 3.0.x   | ✅ |
| < 3.0   | ❌ |

## Reporting a Vulnerability

Video Tools is a Bash wrapper around `ffmpeg`. Security concerns fall into two categories:

### 1. Vulnerabilities in ffmpeg itself
Report these to the [ffmpeg security team](https://ffmpeg.org/security.html?utm_source=github&utm_medium=security&utm_campaign=video-tools).

### 2. Vulnerabilities in Video Tools
If you discover a security issue in Video Tools:

- **Do not** open a public GitHub issue.
- Email the maintainers at [security@celerolab.com](mailto:security@celerolab.com).
- Include a description of the issue and steps to reproduce.
- We will acknowledge receipt within 48 hours and provide a timeline for a fix.

## Known Security Measures

- `LD_LIBRARY_PATH` is unset at startup to prevent library injection.
- Temporary files use `mktemp` with randomized names.
- The batch queue, parallel runner and `run-job` never pass user data through `eval`: arguments are stored and executed as argument arrays, so file names containing `$()`, backticks, quotes or `;` stay literal.
- The configuration file is parsed line by line and never sourced; values are validated on load and on `config set`. Environment variables override the file. The file is written with mode 600.
- Preset names are restricted to `[A-Za-z0-9._-]` so they cannot escape the presets directory.
- Numeric, time, size and choice options are validated before being interpolated into ffmpeg filters (`crop`, `resize`, `thumbnail`, `stabilize`, `trim`, `compress`, `speed`, `split`).
- Input paths starting with `-` are prefixed with `./`; output paths starting with `-` are rejected, and an output that is the same file as an input is refused.
- `install.sh` refuses to overwrite a non-symlink at the target path and offers `--uninstall`.

## Known Limitations

- Output files are written in place (`-y`); atomic write-then-rename is planned.
- Queue, preset and history entries cannot contain newlines.
- ffmpeg itself parses untrusted media: keep it up to date when processing files from untrusted sources.
