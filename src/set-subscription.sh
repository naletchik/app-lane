#!/bin/zsh
# Copy the provider's subscription URL (https://...) to the clipboard, then run this.
#   set-subscription.sh         replace the main subscription
#   set-subscription.sh --add   add the link as an extra subscription (another provider): its servers are
#                               added to the list as "P2-<name>", "P3-<name>"…; the main one stays as is
D=~/.config/claude-tunnel; umask 077
source $D/i18n.sh
url=$(pbpaste | head -1 | tr -d '[:space:]')
url=${url#happ://add/}   # Happ's import link wraps the plain one: happ://add/https://…
[[ $url == https://* ]] || { t "The clipboard has no subscription link (https://…, plain http:// is not accepted). A happ://crypt… link is encrypted: you need the plain https link." "В буфере нет ссылки подписки (https://…, обычный http:// не принимается). Если это happ://crypt… — такой формат зашифрован, нужна обычная https-ссылка."; exit 1; }
slot=1
if [[ $1 == --add && -s $D/subscription.url ]]; then
  for f in $D/subscription.url $D/sub-<2->.url(N); do
    [[ $(<$f) == "$url" ]] && { t "This subscription is already added." "Эта подписка уже добавлена."; exit 3; }
  done
  slot=2; while [[ -e $D/sub-$slot.url ]]; do (( slot++ )); done   # lowest free number: existing names stay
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
