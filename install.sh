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
# the folder holds the subscription, server keys and logs of visited addresses: owner only
chmod 700 $D $D/logs
for f in xray.log watch.log update.log; do touch $D/logs/$f; chmod 600 $D/logs/$f; done
cp $REPO/src/*.sh $REPO/src/make-config.py $REPO/uninstall.sh $D/
rm -f $D/import-happ.sh   # became import-vpn.sh
cp $REPO/TROUBLESHOOTING.md $D/TROUBLESHOOTING.md; cp $REPO/docs/ru/TROUBLESHOOTING.md $D/TROUBLESHOOTING.ru.md
cp $REPO/src/menubar/*.sh $D/menubar/
mkdir -p $D/leakguard; cp $REPO/src/leakguard/* $D/leakguard/   # templates for leakguard-setup.sh
mkdir -p $D/icons; cp $REPO/assets/menubar/*.png $D/icons/   # menu bar status icons (outside menubar/: SwiftBar runs every file there)
# PAC: Claude + the apps chosen in apps.txt. On an upgrade update.sh writes it below, together with the Xray
# config, so the two always route the same domains.
upgrade=0; caches=($D/sub.cache(N) $D/sub-<2->.cache(N))
[[ -s $D/config.json ]] && (( $#caches )) && upgrade=1
if (( ! upgrade )) || [[ ! -s $D/pac/proxy.pac ]]; then /usr/bin/python3 $D/make-config.py --pac $D/pac/proxy.pac >/dev/null; fi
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
  : > $D/leakguard.on   # the tunnel is on: the leak guard (once installed) should hold
  if launchctl print $U/local.claude-tunnel.watch >/dev/null 2>&1; then
    launchctl kickstart -k $U/local.claude-tunnel.watch || true
  else
    launchctl enable $U/local.claude-tunnel.watch
    launchctl bootstrap $U $LA/local.claude-tunnel.watch.plist 2>/dev/null || true
  fi
fi

# Upgrade: the new version may route other domains, so rebuild the Xray config and the PAC from the saved
# subscription now instead of at the next scheduled update. A failure keeps the working config and must not stop
# the installer (set -e).
if (( upgrade )); then
  say "$(t 'Updating the tunnel settings (up to a few minutes if another update is running)' 'Обновляю настройки туннеля (до нескольких минут, если уже идёт другое обновление)')"
  rc=0; $D/update.sh --wait --rebuild >/dev/null || rc=$?
  if (( rc == 75 )); then
    t "   Another update is still running, so the new app addresses are not applied yet. In a few minutes run: $D/update.sh --wait --rebuild" \
      "   Другое обновление ещё идёт, поэтому новые адреса приложений пока не применены. Через несколько минут запустите: $D/update.sh --wait --rebuild"
  elif (( rc )); then
    t "   Could not apply the new app addresses. The tunnel keeps its previous settings. Details: $D/logs/update.log" \
      "   Не удалось применить новые адреса приложений. Туннель остаётся на прежних настройках. Подробности: $D/logs/update.log"
    t "   To try again: $D/update.sh --wait --rebuild" "   Чтобы повторить: $D/update.sh --wait --rebuild"
  fi
fi

say "$(t 'Setting up the menu bar icon' 'Настраиваю значок в строке меню')"
defaults write com.ameba.SwiftBar PluginDirectory "$D/menubar"
osascript -e 'tell application "System Events" to if not (exists login item "SwiftBar") then make login item at end with properties {path:"/Applications/SwiftBar.app", hidden:true}' >/dev/null 2>&1 \
  || t "   Add SwiftBar to login items yourself: System Settings → General → Login Items." "   Добавьте SwiftBar в автозапуск вручную: Системные настройки → Основные → Объекты входа."
open -ga SwiftBar

[[ $1 == --no-setup || ! -t 0 ]] && { say "$(t "Done. Next: $D/set-subscription.sh, then $D/enable.sh" "Готово. Дальше: $D/set-subscription.sh, затем $D/enable.sh")"; exit 0; }

# A VPN app on this Mac (Happ, Hiddify, v2rayN) already has the subscription: offer to take it from there (asks first; the clipboard is the fallback)
if [[ ! -s $D/subscription.url ]] && $D/import-vpn.sh --check; then
  say "$(t 'Your VPN subscription: taking it from your VPN app' 'Подписка VPN: берём из вашего VPN-клиента')"
  rc=0; $D/import-vpn.sh --terminal || rc=$?   # set -e: a refusal must not stop the installer
  (( rc == 1 )) && t "   That did not work. Let's use the link from the clipboard instead." "   Не получилось. Тогда возьмём ссылку из буфера обмена."
fi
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
# Leak guard: firewall rule that keeps Claude from reaching Anthropic past the tunnel (needs the Mac password)
LGP=/Library/LaunchDaemons/local.claude-tunnel.leakguard.plist
LGS="/Library/Application Support/claude-tunnel/leakguard.sh"
if [[ ! -f $LGP ]]; then
  t "Leak guard: while the tunnel is on, the Mac's firewall lets Claude reach Anthropic only through the tunnel." \
    "Защита от утечек: пока туннель включён, файрвол Мака пускает Claude к Anthropic только через туннель."
  read -r "?$(t 'Turn it on? macOS will ask for your Mac password once [Y/n] ' 'Включить? macOS один раз спросит пароль от Мака [Y/n] ')" a
  [[ $a != [nN]* ]] && { $D/leakguard-setup.sh install || true; }
elif ! sed "s#__FLAG__#$D/leakguard.on#g" $D/leakguard/leakguard.sh | cmp -s - "$LGS" \
  || ! cmp -s $D/leakguard/leakguard.pf.conf "${LGS:h}/leakguard.pf.conf" \
  || ! sed "s#__FLAG__#$D/leakguard.on#g" $D/leakguard/local.claude-tunnel.leakguard.plist.in | cmp -s - $LGP; then
  t "The leak guard has an update; macOS will ask for your Mac password." "Для защиты от утечек есть обновление; macOS спросит пароль от Мака."
  $D/leakguard-setup.sh install || true
fi
say "$(t "Done. If something goes wrong: click the icon, or read $D/TROUBLESHOOTING.md" "Готово. Если что-то пойдёт не так: нажмите на значок или откройте $D/TROUBLESHOOTING.ru.md")"
