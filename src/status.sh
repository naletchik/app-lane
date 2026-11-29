#!/bin/zsh
# Show whether the local proxy runs and where Claude sees you.
D=~/.config/claude-tunnel
source $D/i18n.sh
info=$(launchctl print gui/$(id -u)/local.claude-tunnel.proxy 2>/dev/null)
if [[ -z $info ]]; then t "Xray: NOT running (turn on: $D/enable.sh)" "Xray: НЕ запущен (включите: $D/enable.sh)"
elif [[ $info == *"state = running"* ]]; then t "Xray: running" "Xray: работает"
else t "Xray: loaded but not running, see $D/logs/xray.log" "Xray: загружен, но не работает — смотрите $D/logs/xray.log"; fi
trace=$(curl -s --max-time 10 -x http://127.0.0.1:2080 https://claude.ai/cdn-cgi/trace | grep -E "^(ip|loc)=" | tr '\n' ' ')
echo "$(t "Claude sees you as" "Claude видит вас как"): ${trace:-$(t "NO CONNECTION through the tunnel" "НЕТ СВЯЗИ через туннель")}"
t "latest events:" "последние события:"; tail -n 3 $D/logs/update.log 2>/dev/null
