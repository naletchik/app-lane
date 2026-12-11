#!/bin/zsh
# Claude Tunnel leak guard. Runs as root (LaunchDaemon local.claude-tunnel.leakguard): at boot, every 30 s and
# whenever the flag file appears or disappears. While the tunnel is on (the flag exists) it keeps a pf rule that
# refuses direct connections to Anthropic's network, so Claude can reach Anthropic only through the tunnel.
# Installed root-owned by leakguard-setup.sh; it only checks whether the flag exists and never runs or reads
# anything from the user's folder.
FLAG="__FLAG__"
ANCHOR=com.apple/claude-tunnel        # Apple's /etc/pf.conf evaluates every com.apple/* anchor: no edit there
L="/Library/Application Support/claude-tunnel"; RULES=$L/leakguard.pf.conf; STATE=$L/state
PATH=/usr/bin:/bin:/usr/sbin:/sbin
active() { pfctl -a $ANCHOR -sr 2>/dev/null | grep -q '160.79.104.0/21' && pfctl -s info 2>/dev/null | grep -q '^Status: Enabled'; }
if [[ -e $FLAG ]]; then
  pfctl -a $ANCHOR -sr 2>/dev/null | grep -q '160.79.104.0/21' || pfctl -q -a $ANCHOR -f $RULES 2>/dev/null
  # pf is off by default on macOS; -E enables it (a reference that keeps it on, Apple's own rules stay as they are)
  pfctl -s info 2>/dev/null | grep -q '^Status: Enabled' || pfctl -q -E 2>/dev/null
  active && s=on || s=failed
else
  pfctl -a $ANCHOR -sr 2>/dev/null | grep -q . && pfctl -q -a $ANCHOR -F rules 2>/dev/null
  s=idle
fi
# the menu reads this (users cannot query pf); written only on change
[[ $(cat $STATE 2>/dev/null) == $s ]] || { print -r -- $s > $STATE.tmp && chmod 644 $STATE.tmp && mv $STATE.tmp $STATE; }
exit 0
