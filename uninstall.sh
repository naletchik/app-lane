#!/bin/zsh
# Turn the tunnel off, restore proxy settings and remove the launchd agents. Keeps ~/.config/claude-tunnel.
D=$HOME/.config/claude-tunnel; LA=$HOME/Library/LaunchAgents
[[ -x $D/disable.sh ]] && $D/disable.sh
rm -f $LA/local.claude-tunnel.{proxy,pac,env,update}.plist
echo "Службы удалены. Папку с настройками удалите вручную, если не нужна: rm -rf $D"
