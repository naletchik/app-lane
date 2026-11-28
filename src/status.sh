#!/bin/zsh
# Show whether the local proxy runs and where Claude sees you.
D=~/.config/claude-tunnel
info=$(launchctl print gui/$(id -u)/local.claude-tunnel.proxy 2>/dev/null)
if [[ -z $info ]]; then echo "Xray: НЕ запущен (включите: $D/enable.sh)"
elif [[ $info == *"state = running"* ]]; then echo "Xray: работает"
else echo "Xray: загружен, но не работает — смотрите $D/logs/xray.log"; fi
trace=$(curl -s --max-time 10 -x http://127.0.0.1:2080 https://claude.ai/cdn-cgi/trace | grep -E "^(ip|loc)=" | tr '\n' ' ')
echo "Claude видит вас как: ${trace:-НЕТ СВЯЗИ через туннель}"
echo "последние события:"; tail -n 3 $D/logs/update.log 2>/dev/null
