#!/bin/zsh
# Leak guard: while the tunnel is on, macOS's firewall (pf) refuses every direct connection to Anthropic's
# network, so nothing reaches Anthropic directly past the tunnel (PAC not loaded yet, a program that ignores the
# proxy). Not covered: a VPN app with fake-ip DNS (pf sees 198.18.x, not Anthropic's addresses). The rule is
# system-wide (all user accounts). Needs the Mac password once, in the standard macOS dialog.
#   leakguard-setup.sh install   install or update the root part (LaunchDaemon + rules)
#   leakguard-setup.sh remove    remove it and lift the rule
#   leakguard-setup.sh status    prints: on (installed and blocking) | waiting (tunnel on, rule not active) |
#                                idle (installed, tunnel off) | none (not installed)
D=$HOME/.config/claude-tunnel; umask 077
source $D/i18n.sh
L="/Library/Application Support/claude-tunnel"; P=/Library/LaunchDaemons/local.claude-tunnel.leakguard.plist
FLAG=$D/leakguard.on; SRC=${LG_SRC:-$D/leakguard}

# the root daemon writes "on" to $L/state once the rule is loaded and pf is enabled (users cannot query pf;
# a test connection to Anthropic would itself be a leak when the rule is missing)
blocked() { [[ $(cat "$L/state" 2>/dev/null) == on ]]; }

# as_root SCRIPT ARGS...: runs /bin/sh -c SCRIPT ARGS as root after the standard macOS password dialog; each argument is quoted
# (the script is passed as text, so nothing root runs is read from a file the user could swap)
as_root() {
  /usr/bin/osascript -e 'on run argv' \
    -e 'set c to "/bin/sh -c"' \
    -e 'repeat with a in argv' -e 'set c to c & " " & quoted form of (a as text)' -e 'end repeat' \
    -e 'do shell script c with administrator privileges' -e 'end run' "$@" >/dev/null 2>&1
}

case $1 in
  status)
    if [[ ! -f $P ]]; then print none
    elif [[ ! -e $FLAG ]]; then print idle
    elif blocked; then print on
    else print waiting; fi ;;
  install)
    [[ $FLAG =~ '^/[A-Za-z0-9._/-]+$' ]] || { t "Unsupported home folder path: $FLAG" "Неподдерживаемый путь к домашней папке: $FLAG"; exit 1; }
    T=$(mktemp -d $D/.leakguard.XXXXXX) || exit 1
    trap 'rm -rf $T' EXIT
    sed "s#__FLAG__#$FLAG#g" $SRC/leakguard.sh > $T/leakguard.sh
    cp $SRC/leakguard.pf.conf $T/leakguard.pf.conf
    sed "s#__FLAG__#$FLAG#g" $SRC/local.claude-tunnel.leakguard.plist.in > $T/leakguard.plist
    # hashes go to root as arguments: if anything swaps a staged file before root copies it, the copy is refused
    h=$(cd $T && /usr/bin/shasum -a 256 leakguard.sh leakguard.pf.conf leakguard.plist | /usr/bin/awk '{printf "%s ", $1}')
    cat > $T/root.sh <<'EOF'
set -e
T=$1; L="/Library/Application Support/claude-tunnel"; P=/Library/LaunchDaemons/local.claude-tunnel.leakguard.plist
/usr/bin/install -d -o root -g wheel -m 755 "$L"
/usr/bin/install -o root -g wheel -m 755 "$T/leakguard.sh" "$L/leakguard.sh.new"
/usr/bin/install -o root -g wheel -m 644 "$T/leakguard.pf.conf" "$L/leakguard.pf.conf.new"
/usr/bin/install -o root -g wheel -m 644 "$T/leakguard.plist" "$L/leakguard.plist.new"
got=$(cd "$L" && /usr/bin/shasum -a 256 leakguard.sh.new leakguard.pf.conf.new leakguard.plist.new | /usr/bin/awk '{printf "%s ", $1}')
[ "$got" = "$2" ] || { /bin/rm -f "$L"/*.new; exit 3; }
/bin/mv "$L/leakguard.sh.new" "$L/leakguard.sh"; /bin/mv "$L/leakguard.pf.conf.new" "$L/leakguard.pf.conf"
# rules already loaded (tunnel on): replace them now, atomically, so an updated range list takes effect at once
/sbin/pfctl -a com.apple/claude-tunnel -sr 2>/dev/null | grep -q . && /sbin/pfctl -q -a com.apple/claude-tunnel -f "$L/leakguard.pf.conf"
/bin/launchctl bootout system/local.claude-tunnel.leakguard 2>/dev/null || true
/bin/mv "$L/leakguard.plist.new" "$P"
# right after bootout the old job may still be going away: retry
for i in 1 2 3 4 5; do /bin/launchctl bootstrap system "$P" 2>/dev/null && exit 0; sleep 1; done
exit 4
EOF
    as_root "$(<$T/root.sh)" sh $T "$h" || { t "Leak guard NOT installed (password dialog cancelled or an error)." "Защита от утечек НЕ установлена (окно пароля закрыто или ошибка)."; exit 1; }
    if [[ -e $FLAG ]]; then
      for i in {1..8}; do blocked && break; sleep 1; done
      blocked || { t "Leak guard installed, but the rule is not active yet. Check again in a minute (menu bar icon)." "Защита от утечек установлена, но правило пока не действует. Проверьте через минуту (значок в строке меню)."; exit 1; }
      t "Leak guard is on: Claude can reach Anthropic only through the tunnel." "Защита от утечек включена: Claude ходит к Anthropic только через туннель."
    else
      t "Leak guard installed. It works while the tunnel is on." "Защита от утечек установлена. Она действует, пока туннель включён."
    fi ;;
  remove)
    [[ -f $P || -d $L ]] || exit 0
    T=$(mktemp -d $D/.leakguard.XXXXXX) || exit 1
    trap 'rm -rf $T' EXIT
    cat > $T/root.sh <<'EOF'
L="/Library/Application Support/claude-tunnel"; P=/Library/LaunchDaemons/local.claude-tunnel.leakguard.plist
/bin/launchctl bootout system/local.claude-tunnel.leakguard 2>/dev/null
/bin/rm -f "$P"; /bin/rm -rf "$L"
/sbin/pfctl -q -a com.apple/claude-tunnel -F rules 2>/dev/null
exit 0
EOF
    as_root "$(<$T/root.sh)" || { t "Leak guard NOT removed (password dialog cancelled)." "Защита от утечек НЕ удалена (окно пароля закрыто)."; exit 1; }
    t "Leak guard removed." "Защита от утечек удалена." ;;
  *) print -u2 "usage: leakguard-setup.sh install | remove | status"; exit 64 ;;
esac
