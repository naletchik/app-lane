#!/bin/zsh
# Started by launchd: fill in the current physical interface (not Happ's utun) and run Xray.
D=~/.config/claude-tunnel; umask 077
IF=$(netstat -rn -f inet | awk '$1=="default" && $NF !~ /^utun/ {print $NF; exit}')
[[ -z $IF ]] && { echo "$(date) no physical default route yet" >&2; sleep 5; exit 1; }
sed "s/__IFACE__/$IF/g" $D/config.json > $D/config.run.json
exec /opt/homebrew/bin/xray run -c $D/config.run.json
