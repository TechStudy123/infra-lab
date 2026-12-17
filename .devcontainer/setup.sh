#!/usr/bin/env bash
# ラボの機器のイメージを作り、lab コマンドを使えるようにする
set -e
cd "$(dirname "$0")/.."
chmod +x lab
sudo ln -sf "$PWD/lab" /usr/local/bin/lab
./lab build
if command -v starship >/dev/null 2>&1; then
  f="$HOME/.config/starship.toml"; mkdir -p "$HOME/.config"; touch "$f"
  if grep -q '^\[git_branch\]' "$f"; then sed -i '/^\[git_branch\]/,/^\[/{s/^symbol *=.*/symbol = ""/}' "$f"; else printf '\n[git_branch]\nsymbol = ""\n' >> "$f"; fi
fi
