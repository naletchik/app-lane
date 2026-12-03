#!/bin/zsh
# claude-tunnel installer. Safe to re-run (upgrade): keeps your subscription, pinned server and on/off state.
#   ./install.sh            install and walk through setup (subscription → turn on → restart Claude)
#   ./install.sh --no-setup install files only
set -e
REPO=${0:A:h}; D=$HOME/.config/claude-tunnel; LA=$HOME/Library/LaunchAgents; U=gui/$(id -u)
source $REPO/src/i18n.sh
say() { print -P "%B==>%b $*"; }

[[ $(uname) == Darwin ]] || { t "macOS only." "Только для macOS."; exit 1; }
# a fresh Homebrew is not on PATH until the shell restarts
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [[ -x $b ]] && { eval "$($b shellenv)"; break; }; done
command -v brew >/dev/null || { t "Homebrew is required: https://brew.sh. Install it and run install.sh again." "Нужен Homebrew: https://brew.sh — установите его и запустите install.sh снова."; exit 1; }

say "$(t 'Installing dependencies (Xray, SwiftBar)' 'Ставлю зависимости (Xray, SwiftBar)')"
[[ -x /opt/homebrew/bin/xray || -x /usr/local/bin/xray ]] || brew install xray
[[ -d /Applications/SwiftBar.app ]] || brew install --cask swiftbar

say "$(t 'Copying files to' 'Копирую файлы в') $D"
mkdir -p $D/logs $D/pac $D/menubar $LA
cp $REPO/src/*.sh $REPO/src/make-config.py $REPO/uninstall.sh $D/
cp $REPO/TROUBLESHOOTING.md $D/TROUBLESHOOTING.md; cp $REPO/docs/ru/TROUBLESHOOTING.md $D/TROUBLESHOOTING.ru.md
cp $REPO/src/menubar/*.sh $D/menubar/
mkdir -p $D/icons; cp $REPO/assets/menubar/*.png $D/icons/   # menu bar status icons (outside menubar/: SwiftBar runs every file there)
/usr/bin/python3 $D/make-config.py --pac $D/pac/proxy.pac >/dev/null   # Claude + the apps chosen in apps.txt
chmod +x $D/*.sh $D/menubar/*.sh
# "Claude Tunnel.app": sends the notifications under its own name and icon (plain notifications if it cannot be built)
if zsh $REPO/src/notifier/build.sh $D 2>/dev/null; then
  source $D/notify.sh
  ct_notify "Claude Tunnel" "$(t 'Notifications are on. If macOS asks, press Allow.' 'Уведомления включены. Если macOS спросит — нажмите «Разрешить».')"
else
  t "   Could not build the notifier (no Xcode Command Line Tools): notifications will look plain." \
    "   Не удалось собрать уведомлялку (нет Xcode Command Line Tools): уведомления будут простыми."
fi
for f in $REPO/launchd/*.plist.in; do
  label=${${f:t}%.plist.in}
  # first install: off until enable.sh. Re-install (upgrade): keep the user's on/off state.
  [[ -f $LA/$label.plist ]] || launchctl disable $U/$label
  sed "s#__DIR__#$D#g" $f > $LA/$label.plist
done
# The watch agent (auto-reconnect) is new in upgrades: if the tunnel is on, start it now; otherwise
# restart it so it runs the freshly copied watch.sh.
if launchctl print $U/local.claude-tunnel.proxy >/dev/null 2>&1; then
  if launchctl print $U/local.claude-tunnel.watch >/dev/null 2>&1; then
    launchctl kickstart -k $U/local.claude-tunnel.watch || true
  else
    launchctl enable $U/local.claude-tunnel.watch
    launchctl bootstrap $U $LA/local.claude-tunnel.watch.plist 2>/dev/null || true
  fi
fi

say "$(t 'Setting up the menu bar icon' 'Настраиваю значок в строке меню')"
defaults write com.ameba.SwiftBar PluginDirectory "$D/menubar"
osascript -e 'tell application "System Events" to if not (exists login item "SwiftBar") then make login item at end with properties {path:"/Applications/SwiftBar.app", hidden:true}' >/dev/null 2>&1 \
  || t "   Add SwiftBar to login items yourself: System Settings → General → Login Items." "   Добавьте SwiftBar в автозапуск вручную: Системные настройки → Основные → Объекты входа."
open -ga SwiftBar

[[ $1 == --no-setup || ! -t 0 ]] && { say "$(t "Done. Next: $D/set-subscription.sh, then $D/enable.sh" "Готово. Дальше: $D/set-subscription.sh, затем $D/enable.sh")"; exit 0; }

if [[ ! -s $D/subscription.url ]]; then
  say "$(t 'Your VPN subscription link' 'Ссылка подписки VPN-провайдера')"
  t "   Copy your subscription link (https://…) from your VPN provider's website or Telegram bot." \
    "   Скопируйте ссылку подписки (https://…) из личного кабинета или бота провайдера"
  t "   It is the same link you added to Happ / v2rayN / Hiddify. Then press Enter here." \
    "   (это та же ссылка, что вы добавляли в Happ / v2rayN / Hiddify) и нажмите Enter."
  until { read -rs "?   $(t '[Enter when the link is copied; s to skip] ' '[Enter, когда ссылка в буфере обмена; s — пропустить] ')" a || exit 1; }; echo; [[ $a == s ]] || $D/set-subscription.sh; do
    t "   That did not work. Check the link and try again." "   Не получилось. Проверьте ссылку и попробуйте ещё раз."
  done
fi

if launchctl print-disabled $U | grep -q '"local.claude-tunnel.proxy" => disabled' && [[ -s $D/config.json ]]; then
  read -r "?$(t 'Turn the tunnel on now? This sets a system proxy for Claude only [Y/n] ' 'Включить туннель сейчас? Это настроит системный прокси только для Claude [Y/n] ')" a
  if [[ $a != [nN]* ]] && $D/enable.sh; then
    if pgrep -xq Claude; then
      read -r "?$(t 'Restart Claude Desktop now so it picks up the tunnel? [Y/n] ' 'Перезапустить Claude Desktop сейчас, чтобы он подхватил туннель? [Y/n] ')" a
      [[ $a != [nN]* ]] && { osascript -e 'quit app "Claude"'; sleep 3; open -a Claude; }
    fi
    say "$(t 'All set. Look for a tunnel arch with a dot in the menu bar (next to the clock).' 'Всё готово. Ищите арку тоннеля с точкой в строке меню (рядом с часами).')"
  fi
fi
say "$(t "Done. If something goes wrong: click the icon, or read $D/TROUBLESHOOTING.md" "Готово. Если что-то пойдёт не так: нажмите на значок или откройте $D/TROUBLESHOOTING.ru.md")"
