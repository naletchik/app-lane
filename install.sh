#!/bin/zsh
# Install the Claude tunnel into ~/.config/claude-tunnel. The tunnel stays OFF until you run enable.sh.
set -e
REPO=${0:A:h}; D=$HOME/.config/claude-tunnel; LA=$HOME/Library/LaunchAgents; U=gui/$(id -u)
command -v brew >/dev/null || { echo "Нужен Homebrew: https://brew.sh"; exit 1; }
[[ -x /opt/homebrew/bin/xray ]] || brew install xray
mkdir -p $D/logs $D/pac $LA
cp $REPO/src/*.sh $REPO/src/make-config.py $REPO/TROUBLESHOOTING.md $D/; cp $REPO/src/pac/proxy.pac $D/pac/; chmod +x $D/*.sh
# menu bar status icon (SwiftBar plugin)
[[ -d /Applications/SwiftBar.app ]] || brew install --cask swiftbar
mkdir -p $D/menubar; cp $REPO/src/menubar/*.sh $D/menubar/; chmod +x $D/menubar/*.sh
defaults write com.ameba.SwiftBar PluginDirectory "$D/menubar"
for f in $REPO/launchd/*.plist.in; do
  label=${${f:t}%.plist.in}
  # first install: off until enable.sh. Re-install (upgrade): keep the user's on/off state.
  [[ -f $LA/$label.plist ]] || launchctl disable $U/$label
  sed "s#__DIR__#$D#g" $f > $LA/$label.plist
done
echo "Установлено в $D (новая установка — туннель выключен; обновление — состояние сохранено)."
echo "Дальше: скопируйте ссылку подписки и запустите $D/set-subscription.sh, затем $D/enable.sh"
# start the icon now and at every login
osascript -e 'tell application "System Events" to if not (exists login item "SwiftBar") then make login item at end with properties {path:"/Applications/SwiftBar.app", hidden:true}' >/dev/null 2>&1 \
  || echo "Добавьте SwiftBar в автозапуск вручную: Системные настройки → Основные → Объекты входа."
open -ga SwiftBar
