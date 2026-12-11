#!/bin/zsh
# Turn the tunnel off, restore proxy settings and remove the launchd agents. Keeps ~/.config/claude-tunnel.
D=$HOME/.config/claude-tunnel; LA=$HOME/Library/LaunchAgents
[[ -f $D/i18n.sh ]] && source $D/i18n.sh || t() { print -r -- "$1"; }
[[ -x $D/disable.sh ]] && $D/disable.sh
rm -f $D/leakguard.on
if [[ -f /Library/LaunchDaemons/local.claude-tunnel.leakguard.plist ]]; then
  [[ -x $D/leakguard-setup.sh ]] && $D/leakguard-setup.sh remove || \
    t "Leak guard still installed; it does nothing while the tunnel is off. To remove it: $D/leakguard-setup.sh remove" \
      "Защита от утечек осталась установленной; при выключенном туннеле она ничего не делает. Удалить: $D/leakguard-setup.sh remove"
fi
rm -f $LA/local.claude-tunnel.{proxy,pac,env,update,watch}.plist
rm -rf "$D/Claude Tunnel.app"
t "Services removed. To delete settings and logs too: rm -rf $D" "Службы удалены. Папку с настройками удалите вручную, если не нужна: rm -rf $D"
