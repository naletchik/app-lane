#!/bin/zsh
# Started by launchd (watch agent) while the tunnel is on. Brings the tunnel back by itself:
#   - the network card changed (Wi-Fi <-> cable, another adapter)          -> restart Xray at once;
#   - the Mac woke from sleep, or the network came back after a drop        -> once the internet works, check the
#     tunnel and restart Xray only if it does not answer (a closed Mac wakes every ~15 min by itself, and a restart
#     each time would cut working connections and move Claude to the backup server for a moment);
#   - Claude does not answer through the tunnel while the internet works    -> restart Xray, with growing pauses.
# Xray itself waits for a network at login (run.sh exits and launchd retries), so a cold start needs nothing here.
# All code is inside main(): zsh has parsed it before it runs, so install.sh may replace this file mid-loop.
main() {
  zmodload zsh/datetime zsh/stat
  umask 077
  local D=~/.config/claude-tunnel
  local LOG=$D/logs/watch.log LABEL=gui/$(id -u)/local.claude-tunnel.proxy IFF=$D/run.iface
  local STEP=5            # seconds between network checks
  local CHECK_EVERY=60    # seconds between tunnel checks while it works
  local MIN_GAP=15        # never restart Xray more often than this
  local now prev=$EPOCHSECONDS if_now if_xray pending=0 last_restart=0 next_check=0 fails=0 backoff=60 started
  mkdir -p $D/logs

  log() { print -r -- "$(strftime '%F %T' $EPOCHSECONDS) $*" >> $LOG; }
  phys_iface() { netstat -rn -f inet 2>/dev/null | awk '$1=="default" && $NF !~ /^utun/ {print $NF; exit}'; }
  # any HTTP answer from claude.ai through Xray counts (same check as the menu bar icon)
  tunnel_ok() { curl -s --max-time ${1:-8} -o /dev/null -x http://127.0.0.1:2080 https://claude.ai/cdn-cgi/trace; }
  # plain internet, past our proxy: tells "the tunnel is broken" from "there is no internet at all".
  # Several hosts, so one blocked site does not switch off the repair.
  net_ok() {
    local u
    for u in http://captive.apple.com/hotspot-detect.html http://connectivitycheck.gstatic.com/generate_204 https://ya.ru; do
      curl -s --noproxy '*' --max-time 5 -o /dev/null $u && return 0
    done
    return 1
  }
  # when Xray last started (run.sh writes run.iface right before it starts Xray); 0 if unknown
  xray_started() { local -a m; zstat -A m +mtime $IFF 2>/dev/null && print $m[1] || print 0; }
  # returns 1 if the restart was put off by MIN_GAP, so the caller tries again on a later step
  restart() {
    launchctl print $LABEL >/dev/null 2>&1 || return 0   # the tunnel is off: nothing to do
    (( EPOCHSECONDS - last_restart < MIN_GAP )) && return 1
    log "restarting Xray: $1"
    launchctl kickstart -k $LABEL >/dev/null 2>&1
    last_restart=$EPOCHSECONDS; next_check=$(( EPOCHSECONDS + 20 ))
  }

  log "watch started"
  while true; do
    now=$EPOCHSECONDS
    # A loop step that took far longer than STEP means the Mac was asleep.
    if (( now - prev > STEP + 30 )); then
      log "woke up after $(( now - prev )) s"
      (( pending )) || pending=$prev
      next_check=0
    fi
    prev=$now

    if_now=$(phys_iface)
    if [[ -z $if_now ]]; then
      # no network: remember since when, nothing to check until it is back
      (( pending )) || { pending=$now; log "network is gone"; }
    else
      if_xray=""; [[ -r $IFF ]] && if_xray=$(<$IFF)
      if (( pending )); then
        started=$(xray_started)
        # skip if Xray already started after the drop (it found the network by itself)
        if (( started >= pending )); then
          log "network is back ($if_now)"; pending=0
        elif [[ -n $if_xray && $if_xray != $if_now ]]; then
          restart "network is back on another card: $if_xray -> $if_now" && pending=0
        elif tunnel_ok 5; then
          log "network is back ($if_now), the tunnel works"; pending=0
          next_check=$(( EPOCHSECONDS + 20 ))   # look again soon: some old connections may still be dead
        elif net_ok; then
          restart "network is back ($if_now), the tunnel does not answer" && pending=0
        fi   # otherwise the internet is not up yet: try again on the next step
        fails=0; backoff=60
      elif [[ -n $if_xray && $if_xray != $if_now ]]; then
        restart "network card changed: $if_xray -> $if_now"
        fails=0; backoff=60
      elif (( now >= next_check )); then
        if tunnel_ok; then
          (( fails )) && log "tunnel works again"
          fails=0; backoff=60; next_check=$(( now + CHECK_EVERY ))
        elif ! net_ok; then
          next_check=$(( now + 20 ))   # no internet at all: a restart would not help
        else
          (( fails++ ))
          if (( fails >= 2 )); then
            if restart "Claude does not answer through the tunnel"; then
              fails=0; next_check=$(( now + backoff ))
              (( backoff = backoff * 2 > 600 ? 600 : backoff * 2 ))
            else
              next_check=$(( last_restart + MIN_GAP ))
            fi
          else
            next_check=$(( now + 15 ))
          fi
        fi
      fi
    fi

    # keep the log short
    if (( $(wc -l < $LOG 2>/dev/null || print 0) > 400 )); then
      tail -n 200 $LOG > $LOG.tmp.$$ && mv $LOG.tmp.$$ $LOG
    fi
    sleep $STEP
  done
}
main "$@"
