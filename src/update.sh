#!/bin/zsh
# Refresh the provider subscription and rebuild the config.
# Never breaks a working setup: a new subscription is kept only if it alone yields usable servers,
# and a new config is applied only if it builds and passes `xray run -test`.
D=~/.config/claude-tunnel; LOG=$D/logs/update.log; XR=$(for p in /opt/homebrew/bin/xray /usr/local/bin/xray; do [[ -x $p ]] && { print $p; break; }; done); PY=/usr/bin/python3
LABEL=gui/$(id -u)/local.claude-tunnel.proxy; LOCK=$D/.update.lock
umask 077
mkdir -p $D/logs
log() { print -r -- "$(date '+%F %T') $*" >> $LOG; [[ -t 1 ]] && print -r -- "$*"; return 0; }

# Usage: update.sh [--wait] [--candidate FILE]
#   --wait            (interactive callers) wait up to 180 s for a running update instead of skipping; exit 75 if still busy
#   --candidate FILE  FILE holds a new subscription URL: it replaces subscription.url only if it fetches and
#                     validates; otherwise the old URL is kept and the exit code is 2
WAIT=0; CAND=""
while (( $# )); do
  case $1 in --wait) WAIT=1 ;; --candidate) CAND=$2; shift ;; esac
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
  if (( WAIT )); then log "Другое обновление всё ещё выполняется (ждали ${waited} с), пропущено."; exit 75; fi
  log "another update is running, skipped"; exit 0
done
print $$ > $LOCK/pid
SUBTMP=$D/sub.tmp.$$; NEW=$D/config.new.$$
cleanup() {
  rm -f $SUBTMP $NEW $NEW.t.json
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

URLSRC=$D/subscription.url; [[ -n $CAND ]] && URLSRC=$CAND
if [[ -s $URLSRC ]]; then
  URL=$(<$URLSRC); got=""
  URL=${URL//\\/\\\\}; URL=${URL//\"/\\\"}   # escape for curl config syntax
  for proxy in "" "socks5h://127.0.0.1:2083"; do
    # direct attempts must ignore HTTPS_PROXY from the environment (it points at the local proxy, which may be down)
    px=(--noproxy '*'); [[ -n $proxy ]] && px=(-x $proxy)
    for ua in "Happ/2.0"; do
      rm -f $SUBTMP
      # URL goes via stdin (-K -), so it never appears in `ps`
      print -r -- "url = \"$URL\"" | curl -fsSLg --max-time 20 $px -A "$ua" -K - -o $SUBTMP 2>/dev/null || continue
      [[ -s $SUBTMP ]] || continue
      # accepted only if >=1 provider server survives parsing, filtering and xray parsing
      $PY $D/make-config.py --check-sub $SUBTMP >/dev/null 2>&1 || continue
      mv $SUBTMP $D/sub.cache; got="$ua${proxy:+ via tunnel}"; break 2
    done
  done
  rm -f $SUBTMP
  if [[ -n $got ]]; then
    if [[ -n $CAND ]]; then cp $CAND $D/subscription.url.tmp.$$ && mv $D/subscription.url.tmp.$$ $D/subscription.url; fi
    log "Подписка обновлена ($got)"
  elif [[ -n $CAND ]]; then
    log "ОШИБКА: по новой ссылке не удалось получить рабочие серверы. Прежняя ссылка сохранена."; exit 2
  else
    log "ВНИМАНИЕ: подписку обновить не удалось, используется последняя рабочая копия"
  fi
fi

if ! out=$($PY $D/make-config.py --out $NEW 2>&1); then log "ERROR build: $out"; exit 0; fi
if ! sed "s/__IFACE__/en0/g" $NEW > $NEW.t.json || ! $XR run -test -c $NEW.t.json >/dev/null 2>&1; then rm -f $NEW.t.json; log "ERROR: xray test failed, keeping old config"; exit 0; fi
if [[ -f $D/config.json ]] && cmp -s $NEW $D/config.json; then log "no changes ($out)"; exit 0; fi
[[ -f $D/config.json ]] && cp -p $D/config.json $D/config.json.bak && chmod 600 $D/config.json.bak
mv $NEW $D/config.json
log "applied: $out"
# Only restart an already-loaded agent; turning the tunnel on is enable.sh's job.
if launchctl print $LABEL >/dev/null 2>&1; then
  launchctl kickstart -k $LABEL
  up=0; for i in 1 2 3 4 5 6 7 8 9 10; do nc -z 127.0.0.1 2080 2>/dev/null && { up=1; break; }; sleep 1; done
  if (( ! up )); then
    if [[ -f $D/config.json.bak ]]; then
      cp -p $D/config.json.bak $D/config.json
      launchctl kickstart -k $LABEL
      log "ОШИБКА: Xray не запустился с новой конфигурацией, возвращена предыдущая (откат). Новая конфигурация будет пробоваться снова при следующем обновлении."
    else
      log "ОШИБКА: Xray не запустился с новой конфигурацией, отката нет (предыдущей копии не было)."
    fi
  fi
else log "proxy agent not loaded (tunnel off), config saved"; fi
