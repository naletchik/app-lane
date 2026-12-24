#!/bin/zsh
# Turn the Claude tunnel on: Xray + PAC server + system PAC + proxy env for the Code tab.
D=~/.config/claude-tunnel; U=gui/$(id -u); LA=~/Library/LaunchAgents
PAC=http://127.0.0.1:2081/proxy.pac; BK=$D/proxy-backup.tsv
umask 077
source $D/i18n.sh; source $D/notify.sh; source $D/vpn-dns.sh
EB=$D/env-backup.tsv
OURS_PROXY=http://127.0.0.1:2080; OURS_NO=localhost,127.0.0.1,::1,.local   # keep in sync with local.claude-tunnel.env.plist
if [[ ! -s $D/config.json ]]; then
  t "No tunnel config yet (config.json): copy your subscription link and run $D/set-subscription.sh first" "Нет конфигурации туннеля (config.json): сначала скопируйте ссылку подписки и запустите $D/set-subscription.sh"
  t "Nothing was turned on." "Ничего не включено."
  exit 1
fi
services() { networksetup -listallnetworkservices </dev/null | tail -n +2 | sed 's/^\*//'; }

# Remember launchd proxy variables that were set by something else; disable.sh puts them back. First copy wins.
if [[ ! -f $EB ]]; then
  : > $EB.tmp.$$
  for v in HTTPS_PROXY HTTP_PROXY NO_PROXY; do
    cur=$(launchctl getenv $v)
    [[ -n $cur && $cur != $OURS_PROXY && $cur != $OURS_NO ]] && print -r -- "$v"$'\t'"$cur" >> $EB.tmp.$$
  done
  mv $EB.tmp.$$ $EB
fi

# `enable` undoes disable.sh's persistent `launchctl disable`, so the agents also start at every login.
for a in proxy pac env update watch; do
  launchctl enable $U/local.claude-tunnel.$a
  launchctl bootstrap $U $LA/local.claude-tunnel.$a.plist 2>/dev/null
done

# Save each service's previous PAC settings once; disable.sh restores them. Repeated runs keep the first copy.
if [[ ! -f $BK ]]; then
  : > $BK.tmp.$$
  services | while IFS= read -r s; do
    info=$(networksetup -getautoproxyurl "$s" </dev/null)
    url=$(print -r -- "$info" | sed -n 's/^URL: //p'); st=$(print -r -- "$info" | sed -n 's/^Enabled: //p')
    [[ $url == $PAC ]] && { url="(null)"; st=No; }   # never record our own PAC as "previous"
    print -r -- "$s"$'\t'"${st:-No}"$'\t'"${url:-(null)}" >> $BK.tmp.$$
  done
  mv $BK.tmp.$$ $BK
fi

vpn_dns_save
services | while IFS= read -r s; do
  for kind in webproxy securewebproxy socksfirewallproxy; do
    if [[ $(networksetup -get$kind "$s" </dev/null | sed -n 's/^Enabled: //p') == Yes ]]; then
      t "Note: \"$s\" has a manual proxy on ($kind), e.g. a VPN app's \"system proxy\" mode." "Внимание: в «$s» включён ручной прокси ($kind), например «системный прокси» VPN-клиента."
      t "  The PAC file may take priority: other browser traffic would then go direct, bypassing that proxy." "  PAC может взять приоритет: тогда остальной трафик браузеров пойдёт напрямую, мимо этого прокси."
    fi
  done
  # already ours: do not write, every write makes macOS drop the DNS of a connected work VPN (see vpn-dns.sh)
  [[ $(networksetup -getautoproxyurl "$s" </dev/null) == "URL: $PAC"$'\n'"Enabled: Yes" ]] && continue
  networksetup -setautoproxyurl "$s" "$PAC" </dev/null && networksetup -setautoproxystate "$s" on </dev/null
done
# leak guard (if installed): from now on direct connections to Anthropic are refused; disable.sh lifts it
: > $D/leakguard.on
vpn_dns_restore
# Verify the agents really answer; settings stay applied (fail-closed), but never claim success falsely.
ok=0
for i in 1 2 3 4 5 6 7 8; do
  if curl -s --noproxy '*' --max-time 2 -o /dev/null http://127.0.0.1:2081/proxy.pac && nc -z 127.0.0.1 2080 2>/dev/null; then ok=1; break; fi
  sleep 1
done
if (( ! ok )); then
  t "ERROR: the PAC server (127.0.0.1:2081) or Xray (127.0.0.1:2080) does not answer. The tunnel is NOT working." "ОШИБКА: PAC-сервер (127.0.0.1:2081) или Xray (127.0.0.1:2080) не отвечает. Туннель НЕ работает."
  t "Proxy settings stay on. See $D/logs/xray.log and $D/logs/update.log," "Настройки прокси оставлены включёнными (не отменены). Смотрите $D/logs/xray.log и $D/logs/update.log,"
  t "then run $D/enable.sh again or turn it off: $D/disable.sh" "затем повторите $D/enable.sh или выключите: $D/disable.sh"
  exit 1
fi
t "On. Restart Claude Desktop (Cmd+Q, then open it again)." "Включено. Перезапустите Claude Desktop (Cmd+Q и открыть снова)."
