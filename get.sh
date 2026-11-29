#!/bin/zsh
# One-command installer for claude-tunnel:
#   curl -fsSL https://raw.githubusercontent.com/naletchik/claude-tunnel/main/get.sh | zsh
# Downloads the latest version, installs Homebrew if it is missing, then runs install.sh.
main() {
  set -e
  [[ $(uname) == Darwin ]] || { echo "claude-tunnel works on macOS only."; exit 1; }
  # read answers from the keyboard, not from the pipe that carries this script
  if ! (exec </dev/tty) 2>/dev/null; then echo "Run this in the Terminal app."; exit 1; fi
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [[ -x $b ]] && { eval "$($b shellenv)"; break; }; done
  if ! command -v brew >/dev/null; then
    echo "==> Installing Homebrew first (the standard macOS package manager, https://brew.sh)."
    echo "    macOS will ask for your Mac login password; the characters are not shown while you type."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" </dev/tty
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [[ -x $b ]] && { eval "$($b shellenv)"; break; }; done
  fi
  tmp=$(mktemp -d); trap 'rm -rf $tmp' EXIT
  echo "==> Downloading claude-tunnel"
  curl -fsSL https://github.com/naletchik/claude-tunnel/archive/refs/heads/main.tar.gz | tar -xz -C $tmp
  zsh $tmp/claude-tunnel-main/install.sh </dev/tty
}
main "$@"
