#!/bin/zsh
# Actions behind the menu bar buttons. Each one reports its result as a macOS notification.
D=$HOME/.config/claude-tunnel; U=gui/$(id -u)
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
            else note "$(t 'Claude: subscription update failed' 'Claude: подписку обновить не удалось')" "$(t 'Using the last working copy. If this lasts a day, use "New subscription link from the clipboard"' 'Работаем на последней рабочей копии. Если не проходит сутки — «Новая ссылка подписки из буфера»')"; fi ;;
  newsub)   if out=$($D/set-subscription.sh 2>&1); then note "$(t 'Claude: new subscription accepted' 'Claude: новая подписка принята')" "$(t 'Servers updated' 'Серверы обновлены')"
            else note "$(t 'Claude: subscription NOT accepted' 'Claude: подписка НЕ принята')" "$(t 'Copy the https://… link from your VPN provider and press again' 'Скопируйте ссылку https://… из личного кабинета провайдера и нажмите снова')"; fi ;;
  off)      $D/disable.sh >/dev/null; note "$(t 'Tunnel is off' 'Туннель выключен')" "$(t 'Claude goes through your VPN app. Restart Claude Desktop (from the icon menu).' 'Claude идёт через VPN-клиент. Перезапустите Claude Desktop (в меню значка).')" ;;
  on)       if $D/enable.sh >/dev/null; then note "$(t 'Tunnel is on' 'Туннель включён')" "$(t 'Restart Claude Desktop (from the icon menu).' 'Перезапустите Claude Desktop (в меню значка).')"
            else note "$(t 'Tunnel did not turn on' 'Туннель не включился')" "$(t 'Open "What to do if it does not work" in the icon menu.' 'Откройте «Что делать, если не работает» в меню значка.')"; fi ;;
  app)      # turn an app on/off in apps.txt, then rebuild the Xray config and PAC from the cached subscription
            row=$(/usr/bin/python3 $D/make-config.py --apps | awk -F'\t' -v id="$2" '$1 == id') || exit 1
            [[ -n $row ]] || exit 1
            name=$(cut -f3 <<< "$row"); [[ $CT_LANG == ru ]] && name=$(cut -f4 <<< "$row")
            dom=$(cut -f5 <<< "$row"); now=$(( 1 - $(cut -f2 <<< "$row") ))
            AF=$D/apps.txt; prev=$(grep -v '^[[:space:]]*$' $AF 2>/dev/null)
            { grep -vx -- "$2" <<< "$prev" | grep .; (( now )) && print -r -- "$2"; } > $AF.tmp.$$; mv $AF.tmp.$$ $AF
            $D/update.sh --wait --rebuild >/dev/null; rc=$?
            if (( rc == 75 )); then
              print -r -- "$prev" > $AF.tmp.$$; mv $AF.tmp.$$ $AF
              note "$name" "$(t 'Another update is running, try again in a couple of minutes' 'Идёт другое обновление, попробуйте через пару минут')"
            elif grep -q "\"domain:$dom\"" $D/config.json 2>/dev/null; (( $? == 1 - now )) && \
                 grep -q "\"$dom\"" $D/pac/proxy.pac 2>/dev/null; (( $? == 1 - now )); then
              note "$name — $([[ $now == 1 ]] && t 'through the tunnel' 'через туннель' || t 'not through the tunnel' 'не через туннель')" \
                   "$(t 'Quit the app (Cmd+Q) and open it again' 'Закройте приложение (Cmd+Q) и откройте снова')"
            else  # put apps.txt back and make the PAC match it again (config.json may have been rolled back)
              print -r -- "$prev" > $AF.tmp.$$; mv $AF.tmp.$$ $AF
              /usr/bin/python3 $D/make-config.py --pac $D/pac/proxy.pac >/dev/null 2>&1
              note "$name — $(t 'not changed' 'не изменено')" "$(t 'The tunnel config could not be rebuilt. Open logs from the icon menu.' 'Не удалось пересобрать настройки туннеля. Откройте логи в меню значка.')"
            fi ;;
  help)     # the formatted page on GitHub; offline: the local copy in Quick Look
            url=https://github.com/naletchik/claude-tunnel/blob/main/$([[ $CT_LANG == ru ]] && print docs/ru/)TROUBLESHOOTING.md
            if /usr/bin/curl -sI --max-time 4 -o /dev/null https://github.com; then /usr/bin/open "$url"
            else /usr/bin/qlmanage -p $D/TROUBLESHOOTING$([[ $CT_LANG == ru ]] && print .ru).md &>/dev/null &!; fi ;;
  logs)     /usr/bin/open $D/logs ;;
  restart-claude) /usr/bin/osascript -e 'quit app "Claude"'; sleep 3; /usr/bin/open -a Claude ;;
esac
