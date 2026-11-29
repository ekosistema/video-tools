#!/usr/bin/env bash
# ==============================================================================
# Video Tools 3.0
# Copyright (C) 2025 CeleroLab
#
# Description: Installation script — symlinks, completions, and config.
# ==============================================================================

DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
BIN_PATH="$DIR/bin/video-tools"

PREFIX=""
ASSUME_YES=0
UNINSTALL=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --prefix) PREFIX="${2:?--prefix needs a directory}"; shift 2 ;;
    -y|--yes) ASSUME_YES=1; shift ;;
    --uninstall) UNINSTALL=1; shift ;;
    -h|--help)
      echo "Usage: ./install.sh [--prefix DIR] [--yes] [--uninstall]"
      echo "  --prefix DIR  Install the symlink into DIR (non-interactive)"
      echo "  --yes         Accept defaults, ask nothing"
      echo "  --uninstall   Remove the symlinks created by this script"
      exit 0 ;;
    *) echo "[ERROR] Unknown option: $1" >&2; exit 2 ;;
  esac
done

# Remove a symlink only if it points at this checkout
remove_link() {
  local link="$1"
  if [ -L "$link" ] && [ "$(readlink "$link")" = "$BIN_PATH" ]; then
    rm -f "$link" && echo "[OK] Removed $link"
  fi
}

if [ "$UNINSTALL" -eq 1 ]; then
  remove_link "${PREFIX:-$HOME/bin}/video-tools"
  remove_link "/usr/local/bin/video-tools"
  echo "Config in ${XDG_CONFIG_HOME:-$HOME/.config}/video-tools was left untouched."
  exit 0
fi

echo "Installing Video Tools $(tr -d "[:space:]" < "$DIR/VERSION" 2>/dev/null)..."
echo ""

# -- Dependency checks --
if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 3) )); then
  echo "[ERROR] bash 4.3+ is required (found $BASH_VERSION). On macOS: brew install bash" >&2
  exit 1
fi
for dep in ffmpeg ffprobe; do
  command -v "$dep" >/dev/null 2>&1 || echo "[WARN] $dep not found in PATH: install ffmpeg before using video-tools."
done

# Create a symlink without clobbering an unrelated file
link_safely() {
  local target="$1" use_sudo="$2"
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    echo "[ERROR] $target exists and is not a symlink; refusing to overwrite it." >&2
    return 1
  fi
  $use_sudo ln -sf "$BIN_PATH" "$target"
}

chmod +x "$BIN_PATH"
chmod +x "$DIR"/modules/*.sh

# ── Symlink ──────────────────────────────────────────────────────────────────

echo "Where do you want to install the 'video-tools' command?"
echo "1) ~/bin (User local, recommended)"
echo "2) /usr/local/bin (System wide, requires sudo)"
echo "3) Do not create symlink (manage PATH manually)"
echo ""

if [ -n "$PREFIX" ]; then
  choice=1
elif [ "$ASSUME_YES" -eq 1 ]; then
  choice=1
else
  read -rp "Choice [1]: " choice
fi
choice=${choice:-1}

case $choice in
  1)
    TARGET_DIR="${PREFIX:-$HOME/bin}"
    mkdir -p "$TARGET_DIR"
    TARGET_LINK="$TARGET_DIR/video-tools"
    link_safely "$TARGET_LINK" "" && echo "[OK] Symlink created at $TARGET_LINK"

    if [[ ":$PATH:" != *":$TARGET_DIR:"* ]]; then
        echo "[WARN] $TARGET_DIR is not in your PATH."
        echo "Add this line to your ~/.bashrc or ~/.zshrc:"
        echo "  export PATH=\"\$HOME/bin:\$PATH\""
    fi
    ;;
  2)
    TARGET_LINK="/usr/local/bin/video-tools"
    echo "Creating symlink at $TARGET_LINK (may ask for password)..."
    if link_safely "$TARGET_LINK" sudo; then
        echo "[OK] Symlink created at $TARGET_LINK"
    else
        echo "[ERROR] Failed to create symlink."
    fi
    ;;
  3)
    echo "Skipping symlink creation."
    echo "Run the tool using: $BIN_PATH"
    ;;
  *)
    echo "Invalid choice."
    ;;
esac

# ── Shell completions ────────────────────────────────────────────────────────

echo ""
echo "Install shell completions?"
echo "1) Bash completions (~/.bash_completion.d/)"
echo "2) Zsh completions (site-functions)"
echo "3) Skip"
echo ""

if [ "$ASSUME_YES" -eq 1 ] || [ -n "$PREFIX" ]; then
  comp_choice=3
else
  read -rp "Choice [3]: " comp_choice
fi
comp_choice=${comp_choice:-3}

case $comp_choice in
  1)
    COMP_DIR="${HOME}/.bash_completion.d"
    mkdir -p "$COMP_DIR"
    cp "$DIR/completions/video-tools.bash" "$COMP_DIR/"
    echo "[OK] Bash completions installed to $COMP_DIR"
    echo "Add this line to your ~/.bashrc:"
    echo "  source \$HOME/.bash_completion.d/video-tools.bash"
    ;;
  2)
    ZSH_SITE="/usr/local/share/zsh/site-functions"
    if [ -d "$ZSH_SITE" ]; then
      sudo cp "$DIR/completions/_video-tools" "$ZSH_SITE/"
      echo "[OK] Zsh completions installed to $ZSH_SITE"
    else
      mkdir -p "$HOME/.zsh/completions"
      cp "$DIR/completions/_video-tools" "$HOME/.zsh/completions/"
      echo "[OK] Zsh completions installed to $HOME/.zsh/completions"
      echo "Add this to your ~/.zshrc:"
      echo "  fpath=(\$HOME/.zsh/completions \$fpath)"
    fi
    ;;
  3)
    echo "Skipping completions."
    ;;
esac

# ── Config directory ─────────────────────────────────────────────────────────

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/video-tools"
mkdir -p "$CONFIG_DIR/presets" 2>/dev/null
echo ""
echo "[OK] Config directory: $CONFIG_DIR"

echo ""
echo "[OK] Video Tools installation complete!"
echo ""
echo "Quick start:"
echo "  video-tools                  # Interactive menu"
echo "  video-tools split -i video.mp4 -t 30"
echo "  video-tools trim -i video.mp4 -s 00:30 -e 01:30"
echo "  video-tools compress -i video.mp4 -q 23"
echo "  video-tools --help           # All commands"
