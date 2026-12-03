#!/bin/zsh
# <swiftbar.title>Claude tunnel</swiftbar.title>
# <swiftbar.hideAbout>true</swiftbar.hideAbout><swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
# <swiftbar.hideLastUpdated>false</swiftbar.hideLastUpdated><swiftbar.hideDisablePlugin>true</swiftbar.hideDisablePlugin>
# Menu bar status for claude-tunnel (SwiftBar plugin, refreshes every 30 s).
# Shows whether Claude goes through the tunnel and, when something is wrong, what happened and which button fixes it.
D=$HOME/.config/claude-tunnel; A=$D/menubar-action.sh; U=gui/$(id -u)
BAD_LOC=(RU CN HK BY IR KP SY CU MO)
source $D/i18n.sh; source $D/notify.sh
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
OKRE='Subscription updated|Подписка обновлена'   # the Russian form is from logs written by older versions
last_ok=$(grep -E "$OKRE" $D/logs/update.log 2>/dev/null | tail -1 | cut -c1-16)
last_sub=$(grep -E "$OKRE|WARNING: subscription update|ERROR: the new subscription|ВНИМАНИЕ: подписку|ОШИБКА: по новой ссылке" $D/logs/update.log 2>/dev/null | tail -1)
sub_stale=0
if [[ -n $last_ok ]]; then
  age=$(( $(date +%s) - $(date -j -f '%Y-%m-%d %H:%M' "$last_ok" +%s 2>/dev/null || date +%s) ))
  [[ ! $last_sub =~ $OKRE ]] && (( age > 86400 )) && sub_stale=1
fi

# --- decide status ---------------------------------------------------------------------------------
# problem → (what happened, what to press) shown at the top of the menu
problem=""; fix=()
if (( ! enabled )); then
  state=off
elif (( ! running )); then
  state=red; problem=$(t "The tunnel is not running, Claude has no connection" "Туннель не запущен — Claude сейчас без связи")
  fix=(restart off)
elif [[ -z $loc ]]; then
  state=red; problem=$(t "The server does not answer, Claude has no connection" "Сервер не отвечает — Claude сейчас без связи")
  fix=(restart server update off)
elif (( ${BAD_LOC[(Ie)$loc]} )); then
  state=red; problem=$(t "Exit is in a country where Claude does not work ($loc)" "Выход в стране, где Claude не работает ($loc)")
  fix=(server)
elif [[ -n $primary && -n $cur && $cur != $primary ]]; then
  state=yellow; problem=$(t "Main server ($primary) is down, working through the backup ($cur). Your IP changed." "Основной сервер ($primary) недоступен — работаем через запасной ($cur). IP изменился.")
  fix=(server)
else
  state=green
fi
(( sub_stale )) && [[ $state == green ]] && { state=yellow; problem=$(t "The subscription has not updated for over a day, servers may be outdated" "Подписка не обновляется больше суток — серверы могут устареть"); fix=(update newsub); }

# --- notify on change ------------------------------------------------------------------------------
prev=$(cat $D/.menubar-state 2>/dev/null); print -r -- "$state" > $D/.menubar-state
if [[ $state != $prev && -n $prev ]]; then
  case $state in
    red)    ct_notify "$(t 'Claude: no connection' 'Claude: нет связи')" "$problem. $(t 'Open the menu bar icon.' 'Откройте значок в строке меню.')" ;;
    yellow) ct_notify "$(t 'Claude: warning' 'Claude: внимание')" "$problem" ;;
    green)  [[ $prev == (red|yellow) ]] && ct_notify "$(t 'Claude: back to normal' 'Claude: снова в порядке')" "$(t "Connection works ($loc)" "Канал работает ($loc)")" ;;
  esac
fi

# --- render ----------------------------------------------------------------------------------------
# compact title (the logo's arch) so the icon survives a crowded menu bar; details are inside the menu.
# All good / off: a template image macOS paints like system icons; warning / error: amber / red.
# The icons come from install.sh (assets/menubar); without them, a colored circle.
if [[ -r $D/icons/$state.png ]]; then
  [[ $state == (green|off) ]] && kind=templateImage || kind=image
  print -r -- " | $kind=$(base64 -i $D/icons/$state.png | tr -d '\n')"
else
  case $state in green) print "🟢" ;; yellow) print "🟡" ;; red) print "🔴" ;; off) print "⚪" ;; esac
fi
print -- "---"
print "$(t 'Claude tunnel' 'Claude-туннель') | size=11 color=gray"

if [[ $state == off ]]; then
  t "The tunnel is off, Claude goes through your VPN app as before" "Туннель выключен — Claude идёт через VPN-клиент, как раньше"
  act "⏻ $(t 'Turn the tunnel on' 'Включить туннель')" on
  print "$(t 'Then restart Claude Desktop' 'После включения перезапустите Claude Desktop') | size=11"
else
  if [[ -n $problem ]]; then
    print "$(t 'What happened:' 'Что случилось:') | size=11 color=gray"
    print -r -- "$problem"
    print "$(t 'What to press (in this order):' 'Что нажать (по порядку):') | size=11 color=gray"
    n=0
    for f in $fix; do (( n++ )); case $f in
      restart) act "  $n. ↻ $(t 'Restart the tunnel' 'Перезапустить туннель')" restart ;;
      server)  print "  $n. ⇄ $(t 'Switch to another server' 'Переключиться на другой сервер')"; for s in $servers; do act "--$s" pin $s; done ;;
      update)  act "  $n. ⟳ $(t 'Update the subscription now' 'Обновить подписку сейчас')" update ;;
      newsub)  act "  $n. 📋 $(t 'Paste a new subscription link from the clipboard' 'Вставить новую ссылку подписки из буфера')" newsub ;;
      off)     act "  $n. ⏻ $(t 'Still broken: turn the tunnel off (Claude goes through your VPN app)' 'Не помогло — выключить туннель (Claude пойдёт через VPN-клиент)')" off ;;
    esac; done
    print -- "---"
  fi
  [[ -n $loc ]] && print "$(t 'Claude sees you in' 'Claude видит вас'): $loc · $ip" || print "$(t 'Claude sees you in' 'Claude видит вас'): $(t 'no connection' 'нет связи')"
  if [[ -n $primary ]]; then
    print "$(t Server Сервер): ${cur:-$primary} ($([[ ${cur:-$primary} == $primary ]] && t main основной || t backup запасной))"
    print "$(t Main Основной): $primary · $(t backup запасной): ${backup:-—} | size=11 color=gray"
  else
    print "$(t Server Сервер): ${cur:-$(t 'picked automatically' 'выбирается автоматически')} ($(t 'not pinned' 'не закреплён'))"
  fi
  (( happ_vpn )) && t "VPN app: on (Claude does not depend on it)" "VPN-клиент: включён — Claude от него не зависит" \
                 || t "VPN app: off (Claude does not depend on it)" "VPN-клиент: выключен — Claude от него не зависит"
  print "$(t 'Subscription updated' 'Подписка обновлена'): ${last_ok:-$(t never никогда)}$((( sub_stale )) && print ' ⚠️')"
  print -- "---"
  act "↻ $(t 'Restart the tunnel' 'Перезапустить туннель')" restart
  print "⇄ $(t 'Change the main server' 'Сменить основной сервер')"
  for s in $servers; do act "--$s$([[ $s == $primary ]] && print ' ✓')" pin $s; done
  act "--$(t 'Do not pin (fastest)' 'Не закреплять (самый быстрый)')" unpin
  act "⟳ $(t 'Update the subscription now' 'Обновить подписку сейчас')" update
  act "📋 $(t 'New subscription link from the clipboard' 'Новая ссылка подписки из буфера')" newsub
  # several providers: the main subscription plus extra ones (sub-N.url), whose servers are named "PN-…"
  print "🔗 $(t 'Subscriptions' 'Подписки')"
  /usr/bin/python3 $D/make-config.py --subs 2>/dev/null | while IFS=$'\t' read -r n k; do
    if (( n == 1 )); then
      print -r -- "--$(t Main Основная): $k $(t servers серверов) | color=gray"
    else
      when=$(grep -F "Extra subscription $n updated" $D/logs/update.log 2>/dev/null | tail -1 | cut -c1-16)
      old=1; [[ -n $when ]] && (( $(date +%s) - $(date -j -f '%Y-%m-%d %H:%M' "$when" +%s 2>/dev/null || print 0) < 86400 )) && old=0
      print -r -- "--$(t Subscription Подписка) $n (P$n-…): $k $(t servers серверов) · $(t updated обновлена) ${when:-$(t never никогда)}$( (( old )) && print ' ⚠️')"
      act "----✕ $(t 'Remove this subscription' 'Убрать эту подписку')" delsub $n
    fi
  done
  act "--➕ $(t "Add another provider's subscription (link from the clipboard)" 'Добавить подписку другого провайдера (ссылка из буфера)')" addsub
  act "⏻ $(t 'Turn the tunnel off (back to how it was)' 'Выключить туннель (вернуть как было)')" off
fi
# other apps whose service also goes through the tunnel (apps.txt); Claude is always on
print "🧩 $(t 'Apps through the tunnel' 'Приложения через туннель')"
print -r -- "--✓ Claude ($(t always всегда)) | color=gray"
/usr/bin/python3 $D/make-config.py --apps 2>/dev/null | while IFS=$'\t' read -r id on en ru dom; do
  act "--$([[ $CT_LANG == ru ]] && print -r -- "$ru" || print -r -- "$en")$( (( on )) && print ' ✓')" app $id
done
for s in ${(f)"$(/usr/bin/python3 $D/make-config.py --sites 2>/dev/null)"}; do
  print -r -- "--🌐 $s ✓"; act "----✕ $(t 'Remove from the tunnel' 'Убрать из туннеля')" site-del $s
done
act "--➕ $(t 'Add your own site…' 'Добавить свой сайт…')" site-add
print -r -- "--$(t 'After a change, restart that app' 'После переключения перезапустите это приложение') | size=11 color=gray"
print -- "---"
act "❓ $(t 'What to do if it does not work' 'Что делать, если не работает')" help
act "📄 $(t 'Open logs' 'Открыть логи')" logs
act "🔄 $(t 'Restart Claude Desktop' 'Перезапустить Claude Desktop')" restart-claude
