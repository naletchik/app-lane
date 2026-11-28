#!/bin/zsh
# <swiftbar.title>Claude tunnel</swiftbar.title>
# <swiftbar.hideAbout>true</swiftbar.hideAbout><swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
# <swiftbar.hideLastUpdated>false</swiftbar.hideLastUpdated><swiftbar.hideDisablePlugin>true</swiftbar.hideDisablePlugin>
# Menu bar status for claude-tunnel (SwiftBar plugin, refreshes every 30 s).
# Shows whether Claude goes through the tunnel and, when something is wrong, what happened and which button fixes it.
D=$HOME/.config/claude-tunnel; A=$D/menubar-action.sh; U=gui/$(id -u)
BAD_LOC=(RU CN HK BY IR KP SY CU MO)
act() { print -r -- "$1 | bash=$A param1=$2${3:+ param2=$3}${4:+ param3=$4} terminal=false refresh=true"; }

# --- collect state -------------------------------------------------------------------------------
enabled=1; launchctl print-disabled $U 2>/dev/null | grep -q '"local.claude-tunnel.proxy" => disabled' && enabled=0
running=0; launchctl print $U/local.claude-tunnel.proxy 2>/dev/null | grep -q "state = running" && running=1
trace=$(/usr/bin/curl -s --max-time 6 -x http://127.0.0.1:2080 https://claude.ai/cdn-cgi/trace 2>/dev/null)
loc=$(print -r -- "$trace" | sed -n 's/^loc=//p'); ip=$(print -r -- "$trace" | sed -n 's/^ip=//p')
pins=("${(@f)$(cat $D/pinned.txt 2>/dev/null)}"); primary=${pins[1]}; backup=${pins[2]}
# server that served the latest Claude request (from Xray's access log)
cur=$(grep -E '(claude\.ai|anthropic\.com):443 \[in -> s-' $D/logs/xray.log 2>/dev/null | tail -1 | sed -E 's/.*\[in -> s-(.*)\.\]$/\1/')
happ_vpn=0; (( $(netstat -rn -f inet 2>/dev/null | grep -cE '^(128\.0/1|64/2|1) .*utun') > 0 )) && happ_vpn=1
servers=($(grep -E 'applied: OK|no changes \(OK' $D/logs/update.log 2>/dev/null | tail -1 | sed -E 's/.*servers: //; s/\)$//; s/ \[[^]]*\]//g' | tr ',' ' '))
last_ok=$(grep 'Подписка обновлена' $D/logs/update.log 2>/dev/null | tail -1 | cut -c1-16)
last_sub=$(grep -E 'Подписка обновлена|ВНИМАНИЕ: подписку|ОШИБКА: по новой ссылке' $D/logs/update.log 2>/dev/null | tail -1)
sub_stale=0
if [[ -n $last_ok ]]; then
  age=$(( $(date +%s) - $(date -j -f '%Y-%m-%d %H:%M' "$last_ok" +%s 2>/dev/null || date +%s) ))
  [[ $last_sub != *'Подписка обновлена'* ]] && (( age > 86400 )) && sub_stale=1
fi

# --- decide status ---------------------------------------------------------------------------------
# problem → (what happened, what to press) shown at the top of the menu
problem=""; fix=()
if (( ! enabled )); then
  state=off
elif (( ! running )); then
  state=red; problem="Туннель не запущен — Claude сейчас без связи"
  fix=(restart off)
elif [[ -z $loc ]]; then
  state=red; problem="Сервер не отвечает — Claude сейчас без связи"
  fix=(restart server update off)
elif (( ${BAD_LOC[(Ie)$loc]} )); then
  state=red; problem="Выход в стране, где Claude не работает ($loc)"
  fix=(server)
elif [[ -n $primary && -n $cur && $cur != $primary ]]; then
  state=yellow; problem="Основной сервер ($primary) недоступен — работаем через запасной ($cur). IP изменился."
  fix=(server)
else
  state=green
fi
(( sub_stale )) && [[ $state == green ]] && { state=yellow; problem="Подписка не обновляется больше суток — серверы могут устареть"; fix=(update newsub); }

# --- notify on change ------------------------------------------------------------------------------
prev=$(cat $D/.menubar-state 2>/dev/null); print -r -- "$state" > $D/.menubar-state
if [[ $state != $prev && -n $prev ]]; then
  case $state in
    red)    /usr/bin/osascript -e "display notification \"$problem. Откройте значок в строке меню.\" with title \"Claude: нет связи\"" ;;
    yellow) /usr/bin/osascript -e "display notification \"$problem\" with title \"Claude: внимание\"" ;;
    green)  [[ $prev == (red|yellow) ]] && /usr/bin/osascript -e "display notification \"Канал работает ($loc)\" with title \"Claude: снова в порядке\"" ;;
  esac
fi

# --- render ----------------------------------------------------------------------------------------
# compact title (one symbol) so the icon survives a crowded menu bar; details are inside the menu
case $state in
  green)  print "🟢" ;;
  yellow) print "🟡" ;;
  red)    print "🔴" ;;
  off)    print "⚪" ;;
esac
print -- "---"
print "Claude-туннель | size=11 color=gray"

if [[ $state == off ]]; then
  print "Туннель выключен — Claude идёт через Happ, как раньше"
  act "⏻ Включить туннель" on
  print "После включения перезапустите Claude Desktop | size=11"
else
  if [[ -n $problem ]]; then
    print "Что случилось: | size=11 color=gray"
    print -r -- "$problem"
    print "Что нажать (по порядку): | size=11 color=gray"
    n=0
    for f in $fix; do (( n++ )); case $f in
      restart) act "  $n. ↻ Перезапустить туннель" restart ;;
      server)  print "  $n. ⇄ Переключиться на другой сервер"; for s in $servers; do act "--$s" pin $s; done ;;
      update)  act "  $n. ⟳ Обновить подписку сейчас" update ;;
      newsub)  act "  $n. 📋 Вставить новую ссылку подписки из буфера" newsub ;;
      off)     act "  $n. ⏻ Не помогло — выключить туннель (Claude пойдёт через Happ)" off ;;
    esac; done
    print -- "---"
  fi
  [[ -n $loc ]] && print "Claude видит вас: $loc · $ip" || print "Claude видит вас: нет связи"
  if [[ -n $primary ]]; then
    print "Сервер: ${cur:-$primary}$([[ ${cur:-$primary} == $primary ]] && print ' (основной)' || print ' (запасной)')"
    print "Основной: $primary · запасной: ${backup:-—} | size=11 color=gray"
  else
    print "Сервер: ${cur:-выбирается автоматически} (не закреплён)"
  fi
  (( happ_vpn )) && print "Happ: включён — Claude от него не зависит" || print "Happ: выключен — Claude от него не зависит"
  print "Подписка обновлена: ${last_ok:-никогда}$((( sub_stale )) && print ' ⚠️')"
  print -- "---"
  act "↻ Перезапустить туннель" restart
  print "⇄ Сменить основной сервер"
  for s in $servers; do act "--$s$([[ $s == $primary ]] && print ' ✓')" pin $s; done
  act "--Не закреплять (самый быстрый)" unpin
  act "⟳ Обновить подписку сейчас" update
  act "📋 Новая ссылка подписки из буфера" newsub
  act "⏻ Выключить туннель (вернуть как было)" off
fi
print -- "---"
act "❓ Что делать, если не работает" help
act "📄 Открыть логи" logs
act "🔄 Перезапустить Claude Desktop" restart-claude
