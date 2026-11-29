#!/bin/zsh
# Copy the provider's subscription URL (https://...) to the clipboard, then run this.
D=~/.config/claude-tunnel; umask 077
source $D/i18n.sh
url=$(pbpaste | head -1 | tr -d '[:space:]')
[[ $url == http*://* ]] || { t "The clipboard has no subscription link (https://…). A happ://crypt… link is encrypted: you need the plain https link." "В буфере нет ссылки подписки (https://…). Если это happ://crypt… — такой формат зашифрован, нужна обычная https-ссылка."; exit 1; }
# the new URL replaces the saved one only after it fetched and validated (update.sh --candidate)
tmp=$(mktemp $D/.url.XXXXXX) || exit 1
print -r -- "$url" > $tmp
$D/update.sh --wait --candidate $tmp; rc=$?
rm -f $tmp
if (( rc == 2 )); then t "Subscription link NOT accepted, the previous one (if any) is kept." "Ссылка подписки НЕ принята, прежняя (если была) сохранена."; exit 1
elif (( rc == 75 )); then t "Another update is running, the link was not saved. Try again in a couple of minutes." "Идёт другое обновление, ссылка не сохранена. Повторите через пару минут."; exit 1
elif (( rc != 0 )); then t "Update error (code $rc), see $D/logs/update.log" "Ошибка обновления (код $rc), см. $D/logs/update.log"; exit 1; fi
echo; $D/status.sh
launchctl print gui/$(id -u)/local.claude-tunnel.proxy >/dev/null 2>&1 || t "The tunnel is off. Turn it on: $D/enable.sh" "Туннель выключен. Включите его: $D/enable.sh"
