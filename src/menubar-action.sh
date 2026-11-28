#!/bin/zsh
# Actions behind the menu bar buttons. Each one reports its result as a macOS notification.
D=$HOME/.config/claude-tunnel; U=gui/$(id -u)
note() { /usr/bin/osascript -e "display notification \"$2\" with title \"$1\""; }
ok_after() {  # wait until Claude is reachable through the tunnel, then report
  for i in 1 2 3 4 5 6 7 8; do
    loc=$(/usr/bin/curl -s --max-time 5 -x http://127.0.0.1:2080 https://claude.ai/cdn-cgi/trace | sed -n 's/^loc=//p')
    [[ -n $loc ]] && { note "Claude: $1" "Работает, выход: $loc"; return 0; }
    sleep 2
  done
  note "Claude: $1 — не помогло" "Связи нет. Откройте значок в строке меню: там следующий шаг."; return 1
}
case $1 in
  restart)  launchctl kickstart -k $U/local.claude-tunnel.proxy; ok_after "туннель перезапущен" ;;
  pin)      cur=$(head -1 $D/pinned.txt 2>/dev/null)
            if [[ -n $cur && $cur != $2 ]]; then $D/pin.sh "$2" "$cur" >/dev/null; else $D/pin.sh "$2" >/dev/null; fi
            ok_after "основной сервер — $2" ;;
  unpin)    $D/pin.sh --off >/dev/null; ok_after "сервер выбирается автоматически" ;;
  update)   last() { grep 'Подписка обновлена' $D/logs/update.log 2>/dev/null | tail -1 | cut -c1-19; }
            before=$(last); $D/update.sh --wait >/dev/null; rc=$?
            if (( rc == 75 )); then note "Claude: подписка" "Идёт другое обновление, попробуйте через пару минут"
            elif [[ $(last) != $before && -n $(last) ]]; then note "Claude: подписка обновлена" "Серверы актуальны"
            else note "Claude: подписку обновить не удалось" "Работаем на последней рабочей копии. Если не проходит сутки — «Новая ссылка подписки из буфера»"; fi ;;
  newsub)   if out=$($D/set-subscription.sh 2>&1); then note "Claude: новая подписка принята" "Серверы обновлены"
            else note "Claude: подписка НЕ принята" "Скопируйте ссылку https://… из личного кабинета провайдера и нажмите снова"; fi ;;
  off)      $D/disable.sh >/dev/null; note "Туннель выключен" "Claude идёт через Happ. Перезапустите Claude Desktop (в меню значка)." ;;
  on)       if $D/enable.sh >/dev/null; then note "Туннель включён" "Перезапустите Claude Desktop (в меню значка)."
            else note "Туннель не включился" "Откройте «Что делать, если не работает» в меню значка."; fi ;;
  help)     /usr/bin/open -a TextEdit $D/TROUBLESHOOTING.md ;;
  logs)     /usr/bin/open $D/logs ;;
  restart-claude) /usr/bin/osascript -e 'quit app "Claude"'; sleep 3; /usr/bin/open -a Claude ;;
esac
