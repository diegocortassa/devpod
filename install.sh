#!/usr/bin/env bash
set -euo pipefail

REPO_URL="https://github.com/diegocortassa/devpod.git"
INSTALL_DIR="$HOME/.local/share/devpod"
BASHRC="$HOME/.bashrc"

if ! command -v git >/dev/null 2>&1; then
  printf 'Error: git is required to install DevPod.\n' >&2
  exit 1
fi

if [[ -e "$INSTALL_DIR" ]]; then
  if [[ ! -d "$INSTALL_DIR/.git" ]]; then
    printf 'Error: %s exists and is not a DevPod checkout.\n' "$INSTALL_DIR" >&2
    exit 1
  fi

  origin_url=$(git -C "$INSTALL_DIR" remote get-url origin) || {
    printf 'Error: could not read the Git origin in %s.\n' "$INSTALL_DIR" >&2
    exit 1
  }
  case "$origin_url" in
    https://github.com/diegocortassa/devpod|https://github.com/diegocortassa/devpod.git|git@github.com:diegocortassa/devpod|git@github.com:diegocortassa/devpod.git|ssh://git@github.com/diegocortassa/devpod.git)
      ;;
    *)
      printf 'Error: %s is not a checkout of diegocortassa/devpod.\n' "$INSTALL_DIR" >&2
      exit 1
      ;;
  esac
else
  mkdir -p "$(dirname "$INSTALL_DIR")"
  git clone --depth 1 "$REPO_URL" "$INSTALL_DIR"
fi

printf 'Building the DevPod container image...\n'
(cd "$INSTALL_DIR" && bash ./build.sh)

if ! grep -Eq '^[[:space:]]*alias[[:space:]]+devpod=' "$BASHRC" 2>/dev/null; then
  {
    printf '\n# DevPod\n'
    printf '%s\n' "alias devpod='bash \"\$HOME/.local/share/devpod/run.sh\"'"
  } >> "$BASHRC"
  printf 'Added the devpod alias to %s.\n' "$BASHRC"
else
  printf 'An existing devpod alias was found in %s; leaving it unchanged.\n' "$BASHRC"
fi

printf 'Installation complete. Reload your shell with: source %s\n' "$BASHRC"
