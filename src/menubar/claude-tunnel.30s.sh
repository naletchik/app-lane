#!/bin/zsh
# <swiftbar.title>Claude tunnel</swiftbar.title>
# <swiftbar.hideAbout>true</swiftbar.hideAbout><swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
# <swiftbar.hideLastUpdated>true</swiftbar.hideLastUpdated><swiftbar.hideDisablePlugin>true</swiftbar.hideDisablePlugin>
# <swiftbar.hideSwiftBar>true</swiftbar.hideSwiftBar>
# Menu bar status for claude-tunnel (SwiftBar plugin, refreshes every 30 s).
# Shows whether Claude goes through the tunnel and, when something is wrong, what happened and which button fixes it.
D=$HOME/.config/claude-tunnel; A=$D/menubar-action.sh; U=gui/$(id -u)
BAD_LOC=(RU CN HK BY IR KP SY CU MO)
source $D/i18n.sh; source $D/notify.sh

# --- collect state -------------------------------------------------------------------------------
enabled=1; launchctl print-disabled $U 2>/dev/null | grep -q '"local.claude-tunnel.proxy" => disabled' && enabled=0
running=0; launchctl print $U/local.claude-tunnel.proxy 2>/dev/null | grep -q "state = running" && running=1
trace=$(/usr/bin/curl -s --max-time 6 -x http://127.0.0.1:2080 https://claude.ai/cdn-cgi/trace 2>/dev/null)
loc=$(print -r -- "$trace" | sed -n 's/^loc=//p'); ip=$(print -r -- "$trace" | sed -n 's/^ip=//p')
pins=("${(@f)$(cat $D/pinned.txt 2>/dev/null)}"); primary=${pins[1]}; backup=${pins[2]}
# server that served the latest Claude request (from Xray's access log)
cur=$(grep -E '(claude\.ai|anthropic\.com):443 \[in -> s-' $D/logs/xray.log 2>/dev/null | tail -1 | sed -E 's/.*\[in -> s-(.*)\.\]$/\1/')
vpn=(${(f)"$(/usr/bin/python3 $D/make-config.py --vpn-apps 2>/dev/null)"})   # VPN apps to take a subscription from
(( $#vpn == 1 )) && from=$vpn[1] || from=$(t 'the VPN app' 'VPN-клиента')
servers=($(grep -E 'applied: OK|no changes \(OK' $D/logs/update.log 2>/dev/null | tail -1 | sed -E 's/.*servers: //; s/\)$//; s/ \[[^]]*\]//g' | tr ',' ' '))
OKRE='Subscription updated|Подписка обновлена'   # the Russian form is from logs written by older versions
last_ok=$(grep -E "$OKRE" $D/logs/update.log 2>/dev/null | tail -1 | cut -c1-16)
last_sub=$(grep -E "$OKRE|WARNING: subscription update|ERROR: the new subscription|ВНИМАНИЕ: подписку|ОШИБКА: по новой ссылке" $D/logs/update.log 2>/dev/null | tail -1)
sub_stale=0
if [[ -n $last_ok ]]; then
  age=$(( $(date +%s) - $(date -j -f '%Y-%m-%d %H:%M' "$last_ok" +%s 2>/dev/null || date +%s) ))
  [[ ! $last_sub =~ $OKRE ]] && (( age > 86400 )) && sub_stale=1
fi

# plain internet, past our proxy (same hosts as in watch.sh)
net_ok() {
  local u
  for u in http://captive.apple.com/hotspot-detect.html http://connectivitycheck.gstatic.com/generate_204 https://ya.ru; do
    /usr/bin/curl -s --noproxy '*' --max-time 3 -o /dev/null $u && return 0
  done
  return 1
}
# One slow answer is not an outage. streak KIND is true once the same trouble was seen in 3 checks in a row over
# about a minute. A gap over 90 s (the Mac slept) starts the count again, so waking up gets the same grace period.
streak() {
  local now=$(date +%s) kind n first last
  read -r kind n first last < $D/.menubar-streak 2>/dev/null
  if [[ $kind != $1 || $n != <-> || $first != <-> || $last != <-> ]] || (( now - last > 90 )); then n=0; first=$now; fi
  (( n++ )); print -r -- "$1 $n $first $now" > $D/.menubar-streak
  (( n >= 3 && now - first >= 50 ))
}

# --- decide status ---------------------------------------------------------------------------------
# problem → (what happened, what to press) shown at the top of the menu
# States: green, yellow, red, off; plus two that never notify: checking (an answer was missed, not an outage yet)
# and offline (no internet at all). announce=0: show the state in the menu, but do not notify about it yet.
problem=""; fix=(); announce=1; trouble=0
if (( ! enabled )); then
  state=off
elif [[ -z $loc ]] && ! net_ok; then
  state=offline; announce=0
  problem=$(t "This Mac has no internet. The tunnel will reconnect by itself." "На этом Маке нет интернета. Туннель переподключится сам.")
elif [[ -z $loc ]] && { trouble=1; ! streak down; }; then
  state=checking; announce=0
  problem=$(t "The server did not answer in time, checking again" "Сервер не ответил вовремя — проверяем ещё раз")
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
  trouble=1; streak backup || announce=0   # right after a restart Claude may use the backup for a few seconds
  state=yellow; problem=$(t "Main server ($primary) is down, working through the backup ($cur). Your IP changed." "Основной сервер ($primary) недоступен — работаем через запасной ($cur). IP изменился.")
  fix=(server)
else
  state=green
fi
(( sub_stale )) && [[ $state == green ]] && { state=yellow; problem=$(t "The subscription has not updated for over a day, servers may be outdated" "Подписка не обновляется больше суток — серверы могут устареть"); fix=(update newsub); }

(( trouble )) || rm -f $D/.menubar-streak

# --- notify on change ------------------------------------------------------------------------------
# .menubar-state holds the last state the user was told about, so "back to normal" comes only after an alarm
prev=$(cat $D/.menubar-state 2>/dev/null); (( announce )) && print -r -- "$state" > $D/.menubar-state
if (( announce )) && [[ $state != $prev && -n $prev ]]; then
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
icon=$state
case $state in checking) icon=yellow ;; offline) icon=red ;; esac
if [[ -r $D/icons/$icon.png ]]; then
  [[ $icon == (green|off) ]] && kind=templateImage || kind=image
  print -r -- " | $kind=$(base64 -i $D/icons/$icon.png | tr -d '\n')"
else
  case $icon in green) print "🟢" ;; yellow) print "🟡" ;; red) print "🔴" ;; off) print "⚪" ;; esac
fi
print -- "---"

# Menu layout (native look: SF Symbols for icons so they line up, native checkmarks, few words):
#   header + one status line → (problem: what to press) → info rows, each opening its own actions → main actions → help
# Info rows get an explicit text color: SwiftBar greys out rows without an action, which made the menu look disabled.
TXT='color=#1d1d1f,#f2f2f7'; DIM='color=#86868b,#98989d size=12'
row()  { print -r -- "$1 | sfimage=$2 $TXT${3:+ $3}"; }                        # info row (label, symbol, extra)
note() { print -r -- "$1 | $DIM"; }                                             # small grey hint
act()  { local l=$1 sf=$2 x=$3 a=$4; shift 4                                     # button (label, symbol, extra, action, args)
         print -r -- "$l | ${sf:+sfimage=$sf }${x:+$x }bash=$A param1=$a${1:+ param2=$1}${2:+ param3=$2} terminal=false refresh=true"; }
# "today 10:48" / "yesterday 10:48" / "04.12 10:48" instead of a raw timestamp
when() {
  [[ -z $1 ]] && { t never никогда; return; }
  local d=${1%% *} h=${1##* }
  if [[ $d == $(date +%F) ]]; then print -r -- "$(t today сегодня) $h"
  elif [[ $d == $(date -v-1d +%F) ]]; then print -r -- "$(t yesterday вчера) $h"
  else print -r -- "${d[9,10]}.${d[6,7]} $h"; fi
}
servers_menu() {   # submenu items: pick the main server
  for s in $servers; do act "--$s" "" "$([[ $s == $primary ]] && print checked=true)" pin $s; done
  act "--$(t 'Do not pin (fastest)' 'Не закреплять (самый быстрый)')" "" "$([[ -z $primary ]] && print checked=true)" unpin
}

print -r -- "**$(t 'Claude tunnel' 'Claude-туннель')** | md=true size=14 $TXT"
case $state in
  green)  row "$(t 'Working' 'Работает')" checkmark.circle.fill "sfcolor=#34c759" ;;
  yellow) row "$(t 'Working, but needs attention' 'Работает, но есть замечание')" exclamationmark.triangle.fill "sfcolor=#ff9f0a" ;;
  red)    row "$(t 'No connection' 'Нет связи')" xmark.octagon.fill "sfcolor=#ff3b30" ;;
  checking) row "$(t 'Checking the connection' 'Проверяем связь')" arrow.triangle.2.circlepath "sfcolor=#ff9f0a" ;;
  offline)  row "$(t 'No internet' 'Нет интернета')" wifi.slash "sfcolor=#ff3b30" ;;
  off)    row "$(t 'Off' 'Выключен')" pause.circle.fill "sfcolor=#8e8e93" ;;
esac

if [[ $state == off ]]; then
  note "$(t 'Claude goes through your VPN app, as before' 'Claude идёт через VPN-клиент, как раньше')"
  print -- "---"
  if [[ ! -s $D/config.json ]]; then   # no subscription yet (installer skipped it): that comes first
    note "$(t 'First, add your VPN subscription' 'Сначала добавьте подписку VPN')"
    (( $#vpn )) && act "$(t "Take the subscription from $from…" "Взять подписку из $from…")" square.and.arrow.down "" vpnsub
    act "$(t 'Subscription link from the clipboard' 'Ссылка подписки из буфера')" doc.on.clipboard "" newsub
  fi
  act "$(t 'Turn the tunnel on' 'Включить туннель')" power "" on
  note "$(t 'Then restart Claude Desktop' 'После включения перезапустите Claude Desktop')"
else
  if [[ -n $problem ]]; then
    print -r -- "$problem | $TXT size=12"
    (( ${#fix} )) && { print -- "---"; note "$(t 'What to press, in this order' 'Что нажать, по порядку')"; }
    n=0
    for f in $fix; do (( n++ )); case $f in
      restart) act "$n. $(t 'Restart the tunnel' 'Перезапустить туннель')" arrow.clockwise "" restart ;;
      server)  row "$n. $(t 'Switch to another server' 'Переключиться на другой сервер')" arrow.left.arrow.right; servers_menu ;;
      update)  act "$n. $(t 'Update the subscription now' 'Обновить подписку сейчас')" arrow.triangle.2.circlepath "" update ;;
      newsub)  act "$n. $(t 'Paste a new subscription link' 'Вставить новую ссылку подписки')" doc.on.clipboard "" newsub
               (( $#vpn )) && act "   $(t "or take it from $from…" "или взять из $from…")" square.and.arrow.down "" vpnsub ;;
      off)     act "$n. $(t 'Still broken: turn the tunnel off' 'Не помогло — выключить туннель')" power "" off ;;
    esac; done
  fi
  print -- "---"
  # where Claude sees you
  if [[ -n $loc ]]; then row "$(t 'Claude sees you in' 'Claude видит вас'): $loc · $ip" globe
  else row "$(t 'Claude sees you in' 'Claude видит вас'): $(t 'no connection' 'нет связи')" globe; fi
  # server; the submenu switches the main one
  if [[ -z $primary ]]; then
    row "$(t Server Сервер): ${cur:-$(t 'picked automatically' 'выбирается автоматически')}" server.rack
  elif [[ -n $cur && $cur != $primary ]]; then
    row "$(t Server Сервер): $cur ($(t backup запасной))" server.rack
  else
    row "$(t Server Сервер): $primary" server.rack
  fi
  note "--$(t 'Main server' 'Основной сервер')"
  servers_menu
  [[ -n $primary ]] && { print -- "-----"; note "--$(t 'Backup' 'Запасной'): ${backup:-—}"; }
  # subscription; the submenu updates it
  # the row says what the subscription gives (servers); when it last updated is a detail for the submenu
  if (( ${#servers} )); then row "$(t 'Subscription' 'Подписка'): $(nservers ${#servers})$((( sub_stale )) && print ' ⚠︎')" arrow.triangle.2.circlepath
  else row "$(t 'Subscription' 'Подписка')$((( sub_stale )) && print ' ⚠︎')" arrow.triangle.2.circlepath; fi
  note "--$(t 'Updated' 'Обновлена'): $(when "$last_ok") · $(t 'automatically every 6 hours' 'сама, раз в 6 часов')"
  act "--$(t 'Update now' 'Обновить сейчас')" arrow.clockwise "" update
  act "--$(t 'New link from the clipboard' 'Новая ссылка из буфера')" doc.on.clipboard "" newsub
  (( $#vpn )) && act "--$(t "Take the subscription from $from…" "Взять подписку из $from…")" square.and.arrow.down "" vpnsub
  # several providers: the main subscription plus extra ones (sub-N.url), whose servers are named "PN-…"
  print -- "-----"
  /usr/bin/python3 $D/make-config.py --subs 2>/dev/null | while IFS=$'\t' read -r n k; do
    if (( n == 1 )); then
      note "--$(t Main Основная): $(nservers $k)"
    else
      wsub=$(grep -F "Extra subscription $n updated" $D/logs/update.log 2>/dev/null | tail -1 | cut -c1-16)
      old=1; [[ -n $wsub ]] && (( $(date +%s) - $(date -j -f '%Y-%m-%d %H:%M' "$wsub" +%s 2>/dev/null || print 0) < 86400 )) && old=0
      print -r -- "--$(t Subscription Подписка) $n (P$n-…): $(nservers $k) · $(when "$wsub")$( (( old )) && print ' ⚠︎') | sfimage=link $TXT"
      act "----$(t 'Remove this subscription' 'Убрать эту подписку')" xmark "" delsub $n
    fi
  done
  act "--$(t "Add another provider's subscription (link from the clipboard)" 'Добавить подписку другого провайдера (ссылка из буфера)')" plus "" addsub
  # leak guard: the firewall keeps Claude from reaching Anthropic past the tunnel
  case $($D/leakguard-setup.sh status 2>/dev/null) in
    on)      row "$(t 'Leak guard: on' 'Защита от утечек: включена')" checkmark.shield
             act "--$(t 'Remove the leak guard…' 'Удалить защиту от утечек…')" xmark "" leakguard-off ;;
    waiting) row "$(t 'Leak guard: not active yet ⚠︎' 'Защита от утечек: пока не действует ⚠︎')" exclamationmark.shield
             act "--$(t 'Reinstall it (asks for the Mac password)' 'Переустановить (спросит пароль от Мака)')" arrow.clockwise "" leakguard-on ;;
    *)       act "$(t 'Leak guard: off — turn on…' 'Защита от утечек: выключена — включить…')" shield \
                 "tooltip=\"$(t 'Claude will reach Anthropic only through the tunnel, never past it' 'Claude будет ходить к Anthropic только через туннель, в обход — никогда')\"" leakguard-on ;;
  esac
fi
# other apps whose service also goes through the tunnel (apps.txt); Claude is always on.
# With Claude Tunnel.app the full choice is its window and the submenu lists only what is on;
# without it (no Command Line Tools) the submenu lists the whole catalog.
win=0; [[ -x "$D/Claude Tunnel.app/Contents/MacOS/claude-tunnel-notify" ]] && win=1
row "$(t 'Apps through the tunnel' 'Приложения через туннель')" square.grid.2x2
(( win )) && { act "--$(t 'What goes through the tunnel…' 'Что идёт через туннель…')" slider.horizontal.3 "" window; print -- "-----"; }
print -r -- "--Claude ($(t always всегда)) | checked=true $DIM"
/usr/bin/python3 $D/make-config.py --apps 2>/dev/null | while IFS=$'\t' read -r id on en ru dom; do
  (( win && ! on )) && continue
  act "--$([[ $CT_LANG == ru ]] && print -r -- "$ru" || print -r -- "$en")" "" "$( (( on )) && print checked=true)" app $id
done
for s in ${(f)"$(/usr/bin/python3 $D/make-config.py --sites 2>/dev/null)"}; do
  print -r -- "--$s | checked=true $TXT"; act "----$(t 'Remove from the tunnel' 'Убрать из туннеля')" xmark "" site-del $s
done
print -- "-----"
act "--$(t 'Add your own site…' 'Добавить свой сайт…')" plus "" site-add
note "--$(t 'After a change, restart that app or your browser (Cmd+Q)' 'После переключения перезапустите приложение или браузер (Cmd+Q)')"
print -- "---"
if [[ $state != off ]]; then
  act "$(t 'Restart the tunnel' 'Перезапустить туннель')" arrow.clockwise "" restart
  act "$(t 'Turn the tunnel off' 'Выключить туннель')" power "" off
  print -- "---"
fi
act "$(t 'Restart Claude Desktop' 'Перезапустить Claude Desktop')" arrow.counterclockwise "" restart-claude
act "$(t 'What to do if it does not work' 'Что делать, если не работает')" questionmark.circle "" help
act "$(t 'Open logs' 'Открыть логи')" doc.text "" logs
