#!/bin/zsh
# Copy the provider's subscription URL (https://...) to the clipboard, then run this.
#   set-subscription.sh             replace the main subscription
#   set-subscription.sh --add       add the link as an extra subscription (another provider): its servers are
#                                   added to the list as "P2-<name>", "P3-<name>"…; the main one stays as is
#   set-subscription.sh --file F    take the link from file F instead of the clipboard (import-happ.sh)
D=~/.config/claude-tunnel; umask 077
source $D/i18n.sh
add=0; src=""
while (( $# )); do case $1 in --add) add=1 ;; --file) src=$2; shift ;; esac; shift; done
if [[ -n $src ]]; then url=$(head -1 -- $src 2>/dev/null | tr -d '[:space:]')
else url=$(pbpaste | head -1 | tr -d '[:space:]'); fi
url=${url#happ://add/}   # Happ's import link wraps the plain one: happ://add/https://…
if [[ $url != https://* ]]; then
  [[ -n $src ]] && { t "The link is not https://, it was not used." "Ссылка не https://, она не использована."; exit 1; }
  t "The clipboard has no subscription link (https://…, plain http:// is not accepted). A happ://crypt… link is encrypted: you need the plain https link." "В буфере нет ссылки подписки (https://…, обычный http:// не принимается). Если это happ://crypt… — такой формат зашифрован, нужна обычная https-ссылка."; exit 1
fi
slot=1
if (( add )) && [[ -s $D/subscription.url ]]; then
  for f in $D/subscription.url $D/sub-<2->.url(N); do
    [[ $(<$f) == "$url" ]] && { t "This subscription is already added." "Эта подписка уже добавлена."; exit 3; }
  done
  slot=2; while [[ -e $D/sub-$slot.url ]]; do (( slot++ )); done   # lowest free number: existing names stay
else
  # the same link as an extra subscription would bring every server twice
  for f in $D/sub-<2->.url(N); do
    n=${${f:t}#sub-}; n=${n%.url}
    [[ $(<$f) == "$url" ]] && { t "This link is already added as subscription $n. Remove it there first." "Эта ссылка уже добавлена как подписка $n. Сначала уберите её там."; exit 3; }
  done
fi
# the new URL is saved only after it fetched and validated (update.sh --candidate)
tmp=$(mktemp $D/.url.XXXXXX) || exit 1
print -r -- "$url" > $tmp
$D/update.sh --wait --candidate $tmp --slot $slot; rc=$?
rm -f $tmp
if (( rc == 2 )); then
  (( slot == 1 )) && t "Subscription link NOT accepted, the previous one (if any) is kept." "Ссылка подписки НЕ принята, прежняя (если была) сохранена." \
                  || t "Subscription link NOT accepted, nothing was added." "Ссылка подписки НЕ принята, ничего не добавлено."
  exit 1
elif (( rc == 75 )); then t "Another update is running, the link was not saved. Try again in a couple of minutes." "Идёт другое обновление, ссылка не сохранена. Повторите через пару минут."; exit 1
elif (( rc != 0 )); then t "Update error (code $rc), see $D/logs/update.log" "Ошибка обновления (код $rc), см. $D/logs/update.log"; exit 1; fi
(( slot > 1 )) && t "Added as subscription $slot: its servers are named P$slot-…" "Добавлена как подписка $slot: её серверы называются P$slot-…"
echo; $D/status.sh
launchctl print gui/$(id -u)/local.claude-tunnel.proxy >/dev/null 2>&1 || t "The tunnel is off. Turn it on: $D/enable.sh" "Туннель выключен. Включите его: $D/enable.sh"
