#!/bin/zsh
# Actions behind the menu bar buttons. Each one reports its result as a macOS notification.
D=$HOME/.config/claude-tunnel; U=gui/$(id -u); umask 077
source $D/i18n.sh; source $D/notify.sh
note() { ct_notify "$@"; }
ok_after() {  # wait until Claude is reachable through the tunnel, then report
  for i in 1 2 3 4 5 6 7 8; do
    loc=$(/usr/bin/curl -s --max-time 5 -x http://127.0.0.1:2080 https://claude.ai/cdn-cgi/trace | sed -n 's/^loc=//p')
    [[ -n $loc ]] && { note "Claude: $1" "$(t 'Works, exit' 'Работает, выход'): $loc"; return 0; }
    sleep 2
  done
  note "Claude: $1 — $(t 'did not help' 'не помогло')" "$(t 'No connection. Open the menu bar icon for the next step.' 'Связи нет. Откройте значок в строке меню: там следующий шаг.')"; return 1
}
# switch FILE LINE ON NAME DOMAIN: add (ON=1) or remove LINE in FILE (apps.txt / sites.txt), rebuild the Xray
# config and PAC from the cached subscription, check that both route DOMAIN exactly as the lists now say
# (another item may still cover it); otherwise put FILE back.
switch() {
  local f=$1 line=$2 on=$3 name=$4 dom=$5 prev rc want c p
  prev=$(grep -v '^[[:space:]]*$' $f 2>/dev/null)
  { grep -Fvx -- "$line" <<< "$prev" | grep .; (( on )) && print -r -- "$line"; } > $f.tmp.$$; mv $f.tmp.$$ $f
  $D/update.sh --wait --rebuild >/dev/null; rc=$?
  /usr/bin/python3 $D/make-config.py --listed "$dom"; want=$(( $? == 0 ))
  grep -qF "\"domain:$dom\"" $D/config.json 2>/dev/null; c=$(( $? == 0 ))
  grep -qF "\"$dom\"" $D/pac/proxy.pac 2>/dev/null; p=$(( $? == 0 ))
  if (( rc == 75 )); then
    print -r -- "$prev" > $f.tmp.$$; mv $f.tmp.$$ $f
    note "$name" "$(t 'Another update is running, try again in a couple of minutes' 'Идёт другое обновление, попробуйте через пару минут')"
  elif (( c == want && p == want )); then
    note "$name — $( (( want )) && t 'through the tunnel' 'через туннель' || t 'not through the tunnel' 'не через туннель')" \
         "$(t 'Quit the app (for a site, your browser) with Cmd+Q and open it again' 'Закройте приложение (для сайта — браузер) через Cmd+Q и откройте снова')"
  else  # put FILE back and make the PAC match it again (config.json may have been rolled back)
    print -r -- "$prev" > $f.tmp.$$; mv $f.tmp.$$ $f
    /usr/bin/python3 $D/make-config.py --pac $D/pac/proxy.pac >/dev/null 2>&1
    note "$name — $(t 'not changed' 'не изменено')" "$(t 'The tunnel config could not be rebuilt. Open logs from the icon menu.' 'Не удалось пересобрать настройки туннеля. Откройте логи в меню значка.')"
  fi
}
case $1 in
  restart)  launchctl kickstart -k $U/local.claude-tunnel.proxy; ok_after "$(t 'tunnel restarted' 'туннель перезапущен')" ;;
  pin)      cur=$(head -1 $D/pinned.txt 2>/dev/null)
            if [[ -n $cur && $cur != $2 ]]; then $D/pin.sh "$2" "$cur" >/dev/null; else $D/pin.sh "$2" >/dev/null; fi
            ok_after "$(t 'main server' 'основной сервер') — $2" ;;
  unpin)    $D/pin.sh --off >/dev/null; ok_after "$(t 'server is picked automatically' 'сервер выбирается автоматически')" ;;
  update)   last() { grep -E 'Subscription updated|Подписка обновлена' $D/logs/update.log 2>/dev/null | tail -1 | cut -c1-19; }
            before=$(last); $D/update.sh --wait >/dev/null; rc=$?
            if (( rc == 75 )); then note "$(t 'Claude: subscription' 'Claude: подписка')" "$(t 'Another update is running, try again in a couple of minutes' 'Идёт другое обновление, попробуйте через пару минут')"
            elif [[ $(last) != $before && -n $(last) ]]; then note "$(t 'Claude: subscription updated' 'Claude: подписка обновлена')" "$(t 'Servers are up to date' 'Серверы актуальны')"
            else note "$(t 'Claude: subscription update failed' 'Claude: подписку обновить не удалось')" "$(t 'Using the last working copy. If this lasts a day, use "New link from the clipboard"' 'Работаем на последней рабочей копии. Если не проходит сутки — «Новая ссылка из буфера»')"; fi ;;
  newsub)   out=$($D/set-subscription.sh 2>&1); rc=$?
            if (( rc == 0 )); then note "$(t 'Claude: new subscription accepted' 'Claude: новая подписка принята')" "$(t 'Servers updated' 'Серверы обновлены')"
            elif (( rc == 3 )); then note "$(t 'Claude: subscription not changed' 'Claude: подписка не изменена')" "$(print -r -- "$out" | tail -1)"   # already an extra one
            else note "$(t 'Claude: subscription NOT accepted' 'Claude: подписка НЕ принята')" "$(t 'Copy the https://… link from your VPN provider and press again' 'Скопируйте ссылку https://… из личного кабинета провайдера и нажмите снова')"; fi ;;
  vpnsub)   # the subscription from Happ / Hiddify / v2rayN: import-vpn.sh asks in a dialog, then checks the link before saving it
            out=$($D/import-vpn.sh 2>&1); rc=$?
            if (( rc == 0 )); then
              k=$(/usr/bin/python3 $D/make-config.py --subs 2>/dev/null | awk -F'\t' '$1 == 1 {print $2}')
              note "$(t 'Claude: subscription accepted' 'Claude: подписка принята')" "$(print -r -- "$out" | head -1 | sed 's/^[^:]*: //')${k:+ — $(t 'working servers' 'рабочих серверов'): $k}"
              if ! launchctl print $U/local.claude-tunnel.proxy >/dev/null 2>&1; then
                note "$(t 'Claude: the tunnel is off' 'Claude: туннель выключен')" "$(t 'Turn it on from the icon menu, then restart Claude Desktop' 'Включите его в меню значка, затем перезапустите Claude Desktop')"
              fi
            elif (( rc == 5 )); then :   # cancelled
            elif (( rc == 4 )); then note "$(t 'Claude: no subscription found' 'Claude: подписка не нашлась')" "$(print -r -- "$out" | tail -1)"
            else note "$(t 'Claude: subscription NOT accepted' 'Claude: подписка НЕ принята')" "$(print -r -- "$out" | grep -vE '^(Checking|Проверяю)' | head -1)"; fi ;;
  addsub)   out=$($D/set-subscription.sh --add 2>&1); rc=$?
            if (( rc == 0 )); then note "$(t 'Claude: subscription added' 'Claude: подписка добавлена')" "$(print -r -- "$out" | grep -E 'P[0-9]+-' | head -1)"
            elif (( rc == 3 )); then note "$(t 'Claude: subscription not added' 'Claude: подписка не добавлена')" "$(t 'This link is already added' 'Эта ссылка уже добавлена')"
            else note "$(t 'Claude: subscription NOT added' 'Claude: подписка НЕ добавлена')" "$(t "Copy the https://… link from the other VPN provider and press again" 'Скопируйте ссылку https://… из личного кабинета другого провайдера и нажмите снова')"; fi ;;
  delsub)   [[ $2 == <2-> ]] || exit 1
            /usr/bin/osascript -e "display dialog \"$(t "Remove subscription $2 and its servers (P$2-…)? To bring it back you will need its link again." "Убрать подписку $2 и её серверы (P$2-…)? Чтобы вернуть, понадобится её ссылка.")\" buttons {\"$(t Cancel Отмена)\", \"$(t Remove Убрать)\"} default button 1 with title \"Claude Tunnel\"" 2>/dev/null | grep -q "$(t Remove Убрать)" || exit 0
            if $D/remove-subscription.sh $2 >/dev/null; then note "$(t "Claude: subscription $2 removed" "Claude: подписка $2 удалена")" "$(t 'Its servers are no longer used' 'Её серверы больше не используются')"
            else note "$(t 'Claude: subscription not removed' 'Claude: подписка не удалена')" "$(t 'Open logs from the icon menu' 'Откройте логи в меню значка')"; fi ;;
  off)      $D/disable.sh >/dev/null; note "$(t 'Tunnel is off' 'Туннель выключен')" "$(t 'Claude goes through your VPN app. Restart Claude Desktop (from the icon menu).' 'Claude идёт через VPN-клиент. Перезапустите Claude Desktop (в меню значка).')" ;;
  on)       if $D/enable.sh >/dev/null; then note "$(t 'Tunnel is on' 'Туннель включён')" "$(t 'Restart Claude Desktop (from the icon menu).' 'Перезапустите Claude Desktop (в меню значка).')"
            else note "$(t 'Tunnel did not turn on' 'Туннель не включился')" "$(t 'Open "What to do if it does not work" in the icon menu.' 'Откройте «Что делать, если не работает» в меню значка.')"; fi ;;
  app)      # turn an app on/off in apps.txt
            row=$(/usr/bin/python3 $D/make-config.py --apps | awk -F'\t' -v id="$2" '$1 == id')
            [[ -n $row ]] || exit 1
            name=$(cut -f3 <<< "$row"); [[ $CT_LANG == ru ]] && name=$(cut -f4 <<< "$row")
            now=$(( 1 - $(cut -f2 <<< "$row") ))
            switch $D/apps.txt "$2" $now "$name" "$(cut -f5 <<< "$row")" ;;
  site-add) # the user's own site (from the window, or asked for here), kept in sites.txt
            in=$2
            [[ -n $in ]] || in=$(/usr/bin/osascript -e "text returned of (display dialog \"$(t 'Site that should go through the tunnel (for example cursor.com). Its subdomains are included.' 'Сайт, который должен идти через туннель (например, cursor.com). Поддомены включаются тоже.')\" default answer \"\" with title \"$(t 'Add your own site' 'Добавить свой сайт')\")" 2>/dev/null) || exit 0
            if ! dom=$(/usr/bin/python3 $D/make-config.py --norm-site "$in"); then
              note "$(t 'Site not added' 'Сайт не добавлен')" "$(t 'Type a site address like cursor.com' 'Введите адрес сайта вида cursor.com')"; exit 1
            fi
            if /usr/bin/python3 $D/make-config.py --covered "$dom"; then
              note "$dom" "$(t 'Already goes through the tunnel' 'Уже идёт через туннель')"; exit 0
            fi
            switch $D/sites.txt "$dom" 1 "$dom" "$dom" ;;
  site-del) dom=$(/usr/bin/python3 $D/make-config.py --norm-site "$2") || exit 1
            switch $D/sites.txt "$dom" 0 "$dom" "$dom" ;;
  leakguard-on)  # asks for the Mac password in the standard macOS dialog
            if out=$($D/leakguard-setup.sh install 2>&1); then note "$(t 'Leak guard' 'Защита от утечек')" "$out"
            else note "$(t 'Leak guard' 'Защита от утечек')" "$(print -r -- "$out" | tail -1)"; fi ;;
  leakguard-off)
            /usr/bin/osascript -e "display dialog \"$(t 'Remove the leak guard? While the tunnel is on, Claude could then reach Anthropic past the tunnel if something goes wrong.' 'Удалить защиту от утечек? Тогда при сбое Claude сможет обратиться к Anthropic мимо туннеля.')\" buttons {\"$(t Cancel Отмена)\", \"$(t Remove Удалить)\"} default button 1 with title \"Claude Tunnel\"" 2>/dev/null | grep -q "$(t Remove Удалить)" || exit 0
            out=$($D/leakguard-setup.sh remove 2>&1); note "$(t 'Leak guard' 'Защита от утечек')" "$(print -r -- "$out" | tail -1)" ;;
  window)   # "What goes through the tunnel" (Claude Tunnel.app); it keeps one window and brings it forward
            "$D/Claude Tunnel.app/Contents/MacOS/claude-tunnel-notify" --apps &>/dev/null &! ;;
  help)     # the formatted page on GitHub; offline: the local copy in Quick Look
            url=https://github.com/naletchik/claude-tunnel/blob/main/$([[ $CT_LANG == ru ]] && print docs/ru/)TROUBLESHOOTING.md
            if /usr/bin/curl -sI --max-time 4 -o /dev/null https://github.com; then /usr/bin/open "$url"
            else /usr/bin/qlmanage -p $D/TROUBLESHOOTING$([[ $CT_LANG == ru ]] && print .ru).md &>/dev/null &!; fi ;;
  logs)     /usr/bin/open $D/logs ;;
  restart-claude) /usr/bin/osascript -e 'quit app "Claude"'; sleep 3; /usr/bin/open -a Claude ;;
esac
