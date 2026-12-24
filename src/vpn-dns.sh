# Keep a corporate VPN's DNS when the system proxy changes. Sourced by enable.sh and disable.sh.
# Some VPN clients (Continent ZTN) put their DNS servers only into macOS's live network settings, not the saved ones.
# Any networksetup write makes macOS re-apply the saved settings, which drops that DNS: work sites stop resolving.
#   vpn_dns_save      before the change: remember live DNS that differs from the saved one and is reached through a VPN
#   vpn_dns_restore   after the change: if it was dropped, put it back (needs root: the standard macOS password dialog)
typeset -gA VPN_DNS; VPN_DNS=()   # service id -> scutil commands that set its DNS
VPN_DNS_IP= VPN_DNS_IF=           # one of those servers and the VPN interface it is reached through

_dns_key() { print -r -- "Setup:/Network/Service/$1/DNS"; }
_dns_live() { print -r -- "show $(_dns_key $1)" | scutil; }
# _dns_field NAME: values of an array or a plain field from `scutil show` output, on one line
_dns_field() {
  awk -v f="$1" '$1 == f && $3 == "<array>" { a = 1; next } $1 == f { print $3; exit } a && $1 == "}" { exit } a { print $3 }' | xargs
}
_dns_servers() { _dns_live $1 | _dns_field ServerAddresses; }
_route_if() { route -n get "$1" 2>/dev/null | awk '$1 == "interface:" { print $2 }'; }

vpn_dns_save() {
  local id live servers saved domains domain ip dev vpn
  VPN_DNS=() VPN_DNS_IP= VPN_DNS_IF=
  for id in $(print 'list Setup:/Network/Service/.*/DNS' | scutil | sed -nE 's#.*/Service/([0-9A-Fa-f-]+)/DNS$#\1#p'); do
    live=$(_dns_live $id)
    servers=$(_dns_field ServerAddresses <<< "$live")
    # these values end up in a root command: anything but plain addresses and names is ignored
    [[ -n $servers && $servers != *[^0-9A-Fa-f:.\ ]* ]] || continue
    saved=$(/usr/libexec/PlistBuddy -c "Print :NetworkServices:$id:DNS:ServerAddresses" \
      /Library/Preferences/SystemConfiguration/preferences.plist 2>/dev/null | sed '1d;$d' | xargs)
    [[ $servers != $saved ]] || continue
    vpn=
    for ip in ${=servers}; do
      dev=$(_route_if $ip)
      [[ $dev == (utun|ppp|ipsec|tun|tap)<-> ]] && { vpn=1; VPN_DNS_IP=$ip; VPN_DNS_IF=$dev; break; }
    done
    [[ -n $vpn ]] || continue
    domains=$(_dns_field SearchDomains <<< "$live"); domain=$(_dns_field DomainName <<< "$live")
    VPN_DNS[$id]="d.init"$'\n'"d.add ServerAddresses * $servers"
    [[ -n $domains && $domains != *[^A-Za-z0-9._\ -]* ]] && VPN_DNS[$id]+=$'\n'"d.add SearchDomains * $domains"
    [[ -n $domain && $domain != *[^A-Za-z0-9._-]* ]] && VPN_DNS[$id]+=$'\n'"d.add DomainName $domain"
    VPN_DNS[$id]+=$'\n'"set $(_dns_key $id)"
  done
}

# prints the commands for the services whose VPN DNS is not in place now
_vpn_dns_lost() {
  local id
  for id in ${(k)VPN_DNS}; do
    [[ ${VPN_DNS[$id]} == *"ServerAddresses * $(_dns_servers $id)"$'\n'* ]] || print -r -- "${VPN_DNS[$id]}"
  done
}

vpn_dns_restore() {
  local cmds i
  (( ${#VPN_DNS} )) || return 0
  for i in 1 2 3 4 5 6; do   # macOS applies the change a moment later
    cmds=$(_vpn_dns_lost); [[ -n $cmds ]] && break
    sleep 0.5
  done
  [[ -n $cmds ]] || return 0
  # Root re-checks the route: if the VPN went down while the dialog was open, its DNS must not come back.
  /usr/bin/osascript -e 'on run argv' \
    -e 'set c to "/bin/sh -c"' \
    -e 'repeat with a in rest of argv' -e 'set c to c & " " & quoted form of (a as text)' -e 'end repeat' \
    -e 'do shell script c with prompt (item 1 of argv) with administrator privileges' -e 'end run' \
    "$(t "Your work VPN is connected, and macOS has just reset its DNS. Enter the Mac password to put it back, or press Cancel and reconnect the VPN." \
         'Подключён рабочий VPN, и macOS только что сбросила его DNS. Введите пароль от Мака, чтобы вернуть его, или нажмите «Отменить» и переподключите VPN.')" \
    '[ "$(/sbin/route -n get "$1" 2>/dev/null | /usr/bin/awk "/interface:/ { print \$2 }")" = "$2" ] || exit 3
     printf "%s\n" "$3" | /usr/sbin/scutil' \
    sh "$VPN_DNS_IP" "$VPN_DNS_IF" "$cmds" >/dev/null 2>&1
  [[ -z $(_vpn_dns_lost) ]] && return 0
  t "Your work VPN lost its DNS: work sites may not open. Reconnect that VPN." "Рабочий VPN потерял свой DNS: рабочие сайты могут не открываться. Переподключите этот VPN."
  ct_notify "$(t 'Reconnect your work VPN' 'Переподключите рабочий VPN')" "$(t 'macOS reset its DNS, work sites may not open.' 'macOS сбросила его DNS, рабочие сайты могут не открываться.')"
  return 0
}
