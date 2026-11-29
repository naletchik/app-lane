#!/bin/zsh
# Pin Claude's exit server so the IP stays the same across restarts.
#   pin.sh                          show servers and the current pin
#   pin.sh <main> [<backup>]     pin a primary (and backup) server, e.g. pin.sh United_Kingdom-1 Germany-1
#   pin.sh --off                    unpin: pick the fastest server again
D=~/.config/claude-tunnel; umask 077
source $D/i18n.sh
if [[ $1 == --off ]]; then
  rm -f $D/pinned.txt
elif (( $# )); then
  print -l -- "$@" > $D/pinned.txt
else
  echo "$(t Now Сейчас): $(grep -E 'applied|no changes' $D/logs/update.log | tail -1 | sed 's/.*servers: //; s/)$//')"
  echo "$(t Example Пример): $0 United_Kingdom-1 Germany-1"
  exit 0
fi
$D/update.sh --wait
grep -E 'applied|no changes|ERROR' $D/logs/update.log | tail -1
