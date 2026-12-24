#!/bin/zsh
# Turn the Claude tunnel off and restore the previous proxy settings. Stays off after logout/reboot.
D=~/.config/claude-tunnel; U=gui/$(id -u)
PAC=http://127.0.0.1:2081/proxy.pac; BK=$D/proxy-backup.tsv
source $D/i18n.sh; source $D/notify.sh; source $D/vpn-dns.sh
typeset -A bst burl
if [[ -f $BK ]]; then
  while IFS=$'\t' read -r s st url; do [[ -n $s ]] && { bst[$s]=$st; burl[$s]=$url; }; done < $BK
fi
vpn_dns_save
networksetup -listallnetworkservices </dev/null | tail -n +2 | sed 's/^\*//' | while IFS= read -r s; do
  # touch only services that still use our PAC; anything changed since enable.sh is left alone
  [[ $(networksetup -getautoproxyurl "$s" </dev/null | sed -n 's/^URL: //p') == $PAC ]] || continue
  if [[ -n ${burl[$s]} && ${burl[$s]} != "(null)" ]]; then
    networksetup -setautoproxyurl "$s" "${burl[$s]}" </dev/null
  fi
  [[ ${bst[$s]} == Yes ]] && st=on || st=off
  # already so: do not write, every write makes macOS drop the DNS of a connected work VPN (see vpn-dns.sh)
  cur=$(networksetup -getautoproxyurl "$s" </dev/null | sed -n 's/^Enabled: //p')
  [[ $cur == Yes && $st == on || $cur == No && $st == off ]] || networksetup -setautoproxystate "$s" $st </dev/null
done
rm -f $BK
rm -f $D/leakguard.on   # leak guard (if installed) lifts its rule: Claude may go through the VPN app again
# remove our proxy variables (not ones someone else changed since), then restore what enable.sh found
EB=$D/env-backup.tsv
for v in HTTPS_PROXY HTTP_PROXY NO_PROXY; do
  cur=$(launchctl getenv $v)
  [[ $cur == http://127.0.0.1:2080 || $cur == "localhost,127.0.0.1,::1,.local" ]] && launchctl unsetenv $v
done
if [[ -f $EB ]]; then
  while IFS=$'\t' read -r k v; do [[ -n $k && -n $v ]] && launchctl setenv $k "$v"; done < $EB
  rm -f $EB
fi
# bootout stops the agents now; `disable` keeps launchd from loading them again at the next login
for a in watch update env pac proxy; do
  launchctl bootout $U/local.claude-tunnel.$a 2>/dev/null
  launchctl disable $U/local.claude-tunnel.$a
done
vpn_dns_restore
t "Off. Restart Claude Desktop." "Выключено. Перезапустите Claude Desktop."
