#!/bin/zsh
# claude-tunnel installer. Safe to re-run (upgrade): keeps your subscription, pinned server and on/off state.
#   ./install.sh            install and walk through setup (subscription → enable)
#   ./install.sh --no-setup install files only
set -e
REPO=${0:A:h}; D=$HOME/.config/claude-tunnel; LA=$HOME/Library/LaunchAgents; U=gui/$(id -u)
say() { print -P "%B==>%b $*"; }

[[ $(uname) == Darwin ]] || { echo "Только для macOS."; exit 1; }
command -v brew >/dev/null || { echo "Нужен Homebrew: https://brew.sh — установите его и запустите install.sh снова."; exit 1; }

say "Ставлю зависимости (Xray, SwiftBar)"
[[ -x /opt/homebrew/bin/xray || -x /usr/local/bin/xray ]] || brew install xray
[[ -d /Applications/SwiftBar.app ]] || brew install --cask swiftbar

say "Копирую файлы в $D"
mkdir -p $D/logs $D/pac $D/menubar $LA
cp $REPO/src/*.sh $REPO/src/make-config.py $REPO/TROUBLESHOOTING.md $D/
cp $REPO/src/pac/proxy.pac $D/pac/; cp $REPO/src/menubar/*.sh $D/menubar/
chmod +x $D/*.sh $D/menubar/*.sh
for f in $REPO/launchd/*.plist.in; do
  label=${${f:t}%.plist.in}
  # first install: off until enable.sh. Re-install (upgrade): keep the user's on/off state.
  [[ -f $LA/$label.plist ]] || launchctl disable $U/$label
  sed "s#__DIR__#$D#g" $f > $LA/$label.plist
done

say "Настраиваю значок в строке меню"
defaults write com.ameba.SwiftBar PluginDirectory "$D/menubar"
osascript -e 'tell application "System Events" to if not (exists login item "SwiftBar") then make login item at end with properties {path:"/Applications/SwiftBar.app", hidden:true}' >/dev/null 2>&1 \
  || echo "   Добавьте SwiftBar в автозапуск вручную: Системные настройки → Основные → Объекты входа."
open -ga SwiftBar

[[ $1 == --no-setup || ! -t 0 ]] && { say "Готово. Дальше: $D/set-subscription.sh, затем $D/enable.sh"; exit 0; }

if [[ ! -s $D/subscription.url ]]; then
  say "Подписка VPN-провайдера"
  echo "   Скопируйте ссылку подписки (https://…) из личного кабинета или бота провайдера"
  echo "   (это та же ссылка, что вы добавляли в Happ / v2rayN / Hiddify) и нажмите Enter."
  until read -rs "?   [Enter, когда ссылка в буфере обмена; s — пропустить] " a; [[ $a == s ]] || $D/set-subscription.sh; do
    echo "   Не получилось. Проверьте ссылку и попробуйте ещё раз."
  done
fi

if launchctl print-disabled $U | grep -q '"local.claude-tunnel.proxy" => disabled' && [[ -s $D/config.json ]]; then
  read -r "?Включить туннель сейчас? Это настроит системный прокси для Claude [Y/n] " a
  if [[ $a != [nN]* ]]; then
    $D/enable.sh
    say "Перезапустите Claude Desktop (Cmd+Q и открыть снова) — и всё. Статус — значок 🟢 в строке меню."
  fi
fi
say "Готово. Если что-то пойдёт не так: $D/TROUBLESHOOTING.md"
