#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

backup_and_link() {
  local src="$1"
  local dest="$2"

  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
    echo "skip: $dest"
    return
  fi

  if [ -e "$dest" ] || [ -L "$dest" ]; then
    local backup="${dest}.bak.$(date +%Y%m%d%H%M%S)"
    mv "$dest" "$backup"
    echo "backup: $dest -> $backup"
  fi

  ln -s "$src" "$dest"
  echo "link: $dest -> $src"
}

ensure_brew_package() {
  local package="$1"
  shift

  if ! command -v brew >/dev/null 2>&1; then
    echo "brew not found. skip installing $package" >&2
    return 1
  fi

  if brew list "$@" "$package" >/dev/null 2>&1; then
    echo "skip brew install: $package"
    return 0
  fi

  brew install "$@" "$package"
}

ensure_claude_team_commands() {
  ensure_brew_package tmux || true
  ensure_brew_package terminal-notifier || true
  ensure_brew_package node || true

  if command -v claude >/dev/null 2>&1; then
    echo "skip npm install: @anthropic-ai/claude-code"
    return 0
  fi

  if ! command -v npm >/dev/null 2>&1; then
    echo "npm not found. skip installing @anthropic-ai/claude-code" >&2
    return 1
  fi

  npm install -g @anthropic-ai/claude-code
}

setup_swiftbar() {
  local plugin_dir="$HOME/.config/swiftbar/plugins"
  local plugin_source="$ROOT_DIR/swiftbar/plugins"
  local asset_dir=".data/container-ports"
  local test_plugin="$plugin_dir/test.1m.sh"
  local fresh_install=false

  if command -v brew >/dev/null 2>&1 && ! brew list --cask swiftbar >/dev/null 2>&1; then
    fresh_install=true
  fi
  ensure_brew_package swiftbar --cask

  mkdir -p "$plugin_dir/$asset_dir"
  install -C -m 644 "$plugin_source/$asset_dir/podman-box@2x.png" "$plugin_dir/$asset_dir/podman-box@2x.png"
  install -C -m 755 "$plugin_source/container-ports.1m.sh" "$plugin_dir/container-ports.1m.sh"
  if "$fresh_install" && [[ ! -e "$test_plugin" && ! -L "$test_plugin" ]]; then
    install -m 755 "$plugin_source/test.1m.sh" "$test_plugin"
  fi

  if ! defaults read com.ameba.SwiftBar PluginDirectory >/dev/null 2>&1; then
    defaults write com.ameba.SwiftBar PluginDirectory -string "$plugin_dir"
  fi
}

backup_and_link "$ROOT_DIR/.zlogin" "$HOME/.zlogin"
backup_and_link "$ROOT_DIR/.zprofile" "$HOME/.zprofile"
backup_and_link "$ROOT_DIR/.zbashrc" "$HOME/.zbashrc"
backup_and_link "$ROOT_DIR/.zshenv" "$HOME/.zshenv"
backup_and_link "$ROOT_DIR/.eslintrc" "$HOME/.eslintrc"
backup_and_link "$ROOT_DIR/.eslintrc.js" "$HOME/.eslintrc.js"
backup_and_link "$ROOT_DIR/.prettierrc.yaml" "$HOME/.prettierrc.yaml"
backup_and_link "$ROOT_DIR/.gitconfig" "$HOME/.gitconfig"
backup_and_link "$ROOT_DIR/.tmux" "$HOME/.tmux"
backup_and_link "$ROOT_DIR/.tmux.conf" "$HOME/.tmux.conf"

backup_and_link "$ROOT_DIR/bash" "$HOME/bash"
backup_and_link "$ROOT_DIR/zsh" "$HOME/zsh"
backup_and_link "$ROOT_DIR/command" "$HOME/command"
backup_and_link "$ROOT_DIR/shell" "$HOME/shell"

source "$ROOT_DIR/install/worktrunk.sh"
setup_worktrunk

ensure_claude_team_commands
setup_swiftbar

if [ ! -d "$HOME/.tmux/plugins/tpm" ]; then
  git clone https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm"
fi

bash "$ROOT_DIR/install/common.sh"

echo "mac setup completed."
