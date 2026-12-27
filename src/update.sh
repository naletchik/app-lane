#!/bin/zsh
# Refresh the provider subscription and rebuild the config.
# Never breaks a working setup: a new subscription is kept only if it alone yields usable servers,
# and a new config is applied only if it builds and passes `xray run -test`.
D=~/.config/claude-tunnel; LOG=$D/logs/update.log; XR=$(for p in /opt/homebrew/bin/xray /usr/local/bin/xray; do [[ -x $p ]] && { print $p; break; }; done); PY=/usr/bin/python3
LABEL=gui/$(id -u)/local.claude-tunnel.proxy; LOCK=$D/.update.lock
umask 077
mkdir -p $D/logs
log() { print -r -- "$(date '+%F %T') $*" >> $LOG; [[ -t 1 ]] && print -r -- "$*"; return 0; }

# Usage: update.sh [--wait] [--rebuild] [--candidate FILE [--slot N]]
#   --rebuild         only rebuild the config and PAC from the cached subscription (after a change in apps.txt
#                     or an upgrade); exit 1 if they were not applied (otherwise such failures are only logged)
#   --wait            (interactive callers) wait up to 180 s for a running update instead of skipping; exit 75 if still busy
#   --candidate FILE  FILE holds a new subscription URL: it replaces subscription.url only if it fetches and
#                     validates; otherwise the old URL is kept and the exit code is 2
#   --slot N          with --candidate: the subscription slot (1 = main, default; N >= 2 = an extra provider)
WAIT=0; CAND=""; REBUILD=0; SLOT=1; RC=0
while (( $# )); do
  case $1 in --wait) WAIT=1 ;; --rebuild) REBUILD=1 ;; --candidate) CAND=$2; shift ;; --slot) SLOT=$2; shift ;; esac
  shift
done

# One run at a time (launchd timer vs set-subscription.sh). A lock whose owner is gone is stale.
acquire() {
  mkdir $LOCK 2>/dev/null && return 0
  local pid; pid=$(cat $LOCK/pid 2>/dev/null)
  [[ -n $pid ]] && kill -0 $pid 2>/dev/null && return 1
  # no pid yet: the owner may have only just created the lock; treat it as stale after 2 minutes
  [[ -z $pid && -n $(find $LOCK -maxdepth 0 -mmin -2 2>/dev/null) ]] && return 1
  rm -rf $LOCK; mkdir $LOCK 2>/dev/null
}
waited=0
until acquire; do
  if (( WAIT && waited < 180 )); then sleep 2; (( waited += 2 )); continue; fi
  if (( WAIT )); then log "another update is still running (waited ${waited} s), skipped"; exit 75; fi
  log "another update is running, skipped"; exit 0
done
print $$ > $LOCK/pid
SUBTMP=$D/sub.tmp.$$; NEW=$D/config.new.$$
cleanup() {
  rm -f $SUBTMP $NEW $NEW.t.json $D/sub*.cache.new.$$(N) $D/sub*.url.tmp.$$(N)
  tail -n 300 $LOG > $LOG.tmp.$$ 2>/dev/null && mv $LOG.tmp.$$ $LOG
  rm -rf $LOCK
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP

# xray.log is written by launchd in append mode: keep it under ~1 MB without replacing the file.
SBLOG=$D/logs/xray.log
if [[ -f $SBLOG ]] && (( $(stat -f %z $SBLOG) > 1048576 )); then
  tail -c 262144 $SBLOG > $SBLOG.tmp.$$ && cat $SBLOG.tmp.$$ > $SBLOG; rm -f $SBLOG.tmp.$$
fi

# Subscriptions: slot 1 = subscription.url / sub.cache (the main one), extra slots N >= 2 =
# sub-N.url / sub-N.cache (another provider; its servers are named "PN-<name>" by make-config.py).
# Each slot is fetched on its own: a slot that fails keeps its last working copy, the others still update.
url_of()   { (( $1 == 1 )) && print $D/subscription.url || print $D/sub-$1.url; }
cache_of() { (( $1 == 1 )) && print $D/sub.cache || print $D/sub-$1.cache; }
# fetch URLFILE CACHE: download, keep it in CACHE only if it yields >= 1 usable server; prints how it got it
fetch() {
  local URL proxy px ua
  URL=$(<$1)
  URL=${URL//\\/\\\\}; URL=${URL//\"/\\\"}   # escape for curl config syntax
  for proxy in "" "socks5h://127.0.0.1:2083"; do
    # direct attempts must ignore HTTPS_PROXY from the environment (it points at the local proxy, which may be down)
    px=(--noproxy '*'); [[ -n $proxy ]] && px=(-x $proxy)
    for ua in "Happ/2.0"; do
      rm -f $SUBTMP
      # URL goes via stdin (-K -), so it never appears in `ps`
      # https only, redirects included: a plain-http link or redirect would let anyone on the network swap the servers
      print -r -- "url = \"$URL\"" | curl -fsSLg --proto "=https" --proto-redir "=https" --max-filesize 5000000 \
        --max-time 20 $px -A "$ua" -K - -o $SUBTMP 2>/dev/null || continue
      [[ -s $SUBTMP ]] || continue
      # accepted only if >=1 provider server survives parsing, filtering and xray parsing
      $PY $D/make-config.py --check-sub $SUBTMP >/dev/null 2>&1 || continue
      mv $SUBTMP $2; print -r -- "$ua${proxy:+ via tunnel}"; return 0
    done
  done
  rm -f $SUBTMP; return 1
}
# log names: the main slot keeps the old wording (the menu and older logs rely on it)
subname() { (( $1 == 1 )) && print "subscription" || print "extra subscription $1"; }

if [[ -n $CAND ]]; then
  # a new link for slot $SLOT: saved only if it fetches and validates
  if got=$(fetch $CAND $(cache_of $SLOT).new.$$) && mv $(cache_of $SLOT).new.$$ $(cache_of $SLOT); then
    cp $CAND $(url_of $SLOT).tmp.$$ && mv $(url_of $SLOT).tmp.$$ $(url_of $SLOT)
    s=$(subname $SLOT); log "${(C)s[1]}${s[2,-1]} updated ($got)"
  else
    rm -f $(cache_of $SLOT).new.$$
    (( SLOT == 1 )) && log "ERROR: the new subscription link gave no working servers, the previous link is kept" \
                    || log "ERROR: the new extra subscription link gave no working servers, it was not added"
    exit 2
  fi
elif (( ! REBUILD )); then
  for f in $D/subscription.url(N) $D/sub-<2->.url(Nn); do
    [[ -s $f ]] || continue
    n=1; [[ ${f:t} == sub-* ]] && { n=${${f:t}#sub-}; n=${n%.url}; }
    s=$(subname $n)
    if [[ $(<$f) != https://* ]]; then log "WARNING: $s update failed: the link is not https://, paste an https link (using the last working copy)"; continue; fi
    if got=$(fetch $f $(cache_of $n)); then log "${(C)s[1]}${s[2,-1]} updated ($got)"
    else log "WARNING: $s update failed, using the last working copy"; fi
  done
fi

if ! out=$($PY $D/make-config.py --out $NEW 2>&1); then log "ERROR build: $out"; exit $REBUILD; fi
if ! sed "s/__IFACE__/en0/g" $NEW > $NEW.t.json || ! $XR run -test -c $NEW.t.json >/dev/null 2>&1; then rm -f $NEW.t.json; log "ERROR: xray test failed, keeping old config"; exit $REBUILD; fi
# PAC (Claude + apps.txt): system proxy for desktop apps. Written only with a config that passed the test,
# so the two route the same domains. The pac agent serves the file as is: no restart needed.
if ! out_pac=$($PY $D/make-config.py --pac $D/pac/proxy.pac 2>&1); then log "ERROR pac: $out_pac"; RC=$REBUILD; fi
if [[ -f $D/config.json ]] && cmp -s $NEW $D/config.json; then log "no changes ($out)"; exit $RC; fi
[[ -f $D/config.json ]] && cp -p $D/config.json $D/config.json.bak && chmod 600 $D/config.json.bak
mv $NEW $D/config.json
log "applied: $out"
# Only restart an already-loaded agent; turning the tunnel on is enable.sh's job.
if launchctl print $LABEL >/dev/null 2>&1; then
  launchctl kickstart -k $LABEL
  up=0; for i in 1 2 3 4 5 6 7 8 9 10; do nc -z 127.0.0.1 2080 2>/dev/null && { up=1; break; }; sleep 1; done
  if (( ! up )); then
    RC=$REBUILD
    if [[ -f $D/config.json.bak ]]; then
      cp -p $D/config.json.bak $D/config.json
      launchctl kickstart -k $LABEL
      log "ERROR: Xray did not start with the new config, rolled back to the previous one (the new one will be retried at the next update)"
    else
      log "ERROR: Xray did not start with the new config and there is no previous copy to roll back to"
    fi
  fi
else log "proxy agent not loaded (tunnel off), config saved"; fi
exit $RC
