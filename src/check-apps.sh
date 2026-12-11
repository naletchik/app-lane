#!/bin/zsh
# Checks whether the installed (and chosen) apps of the catalog work without the tunnel, and tells the user once
# when an installed app that is not in the tunnel only works through it.
# Runs only when the user asks: the check opens each service directly from the real IP (and through the tunnel),
# which the user's ISP and the services can see, so it never runs on a schedule.
#   check-apps.sh            check and notify
#   check-apps.sh --quiet    check only (the window's "Check now")
# Results: probe.json (read by the window). Notified apps: probe-notified.txt, one id per line, so each app is
# suggested at most once; turning it on and off again does not repeat the suggestion.
D=$HOME/.config/claude-tunnel; LOG=$D/logs/update.log
source $D/i18n.sh; source $D/notify.sh
umask 077
# one check at a time: a second caller just waits for the running one (the window reads probe.json afterwards)
LOCK=$D/.check.lock
got=0; for i in {1..30}; do mkdir $LOCK 2>/dev/null && { got=1; break; }; sleep 1; done
(( got )) || { rm -rf $LOCK; mkdir $LOCK 2>/dev/null || exit 0; }   # a check takes ~10 s: older = stale
trap 'rm -rf $LOCK' EXIT

out=$(/usr/bin/python3 $D/make-config.py --probe 2>&1) || { print -r -- "$(date '+%F %T') WARNING: app check failed: $out" >> $LOG; exit 1; }
blocked=(); names=(); summary=()
while IFS=$'\t' read -r id v inst on en ru dv tv; do
  [[ -n $id ]] || continue
  summary+=("$id $v ($dv/$tv)")
  [[ $v == blocked && $inst == 1 && $on == 0 ]] || continue
  grep -qFx -- "$id" $D/probe-notified.txt 2>/dev/null && continue
  blocked+=($id); names+=("$([[ $CT_LANG == ru ]] && print -r -- "$ru" || print -r -- "$en")")
done <<< "$out"
# one line per check (update.log is trimmed to 300 lines and the menu reads the subscription lines from it)
print -r -- "$(date '+%F %T') app check (direct/tunnel): ${(j:, :)summary}" >> $LOG
[[ $1 == --quiet ]] && exit 0
(( $#blocked )) || exit 0
print -rl -- $blocked >> $D/probe-notified.txt
ct_notify "$(t "Works only through the tunnel: ${(j:, :)names}" "Работает только через туннель: ${(j:, :)names}")" \
  "$(t 'Turn it on in the menu bar icon → What goes through the tunnel.' 'Включите в значке в строке меню → «Что идёт через туннель».')" apps
