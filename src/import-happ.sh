#!/bin/zsh
# Take the subscription from Happ (the VPN app), so the user does not have to copy the link by hand.
# Happ writes each subscription's link to its log (~/Library/Application Support/Happ/logs/subscription_log.txt)
# every time it refreshes it; make-config.py reads the link from there. The link itself is never shown or
# logged: the user sees the provider's name, site and server count. Then it goes through
# set-subscription.sh --file, so it is saved only after it fetched and passed the checks.
#   import-happ.sh             ask in macOS dialogs (menu): confirm the one found, or pick one of several
#   import-happ.sh --terminal  the same questions in the terminal (install.sh)
#   import-happ.sh --check     exit 0 if Happ's log has at least one subscription, ask nothing
# Exit: 0 accepted, 1 not accepted (the output says why), 4 nothing found in Happ, 5 cancelled
D=~/.config/claude-tunnel; PY=/usr/bin/python3; umask 077
source $D/i18n.sh
LOG="$HOME/Library/Application Support/Happ/logs/subscription_log.txt"
mode=dialog; [[ $1 == --terminal ]] && mode=terminal

subs=(${(f)"$($PY $D/make-config.py --happ-subs "$LOG" 2>/dev/null)"})
[[ $1 == --check ]] && { (( $#subs )); exit; }
if (( ! $#subs )); then
  # the clipboard item has different names with and without a subscription, so no name here
  if [[ ! -r $LOG ]]; then
    t "Happ was not found on this Mac (or it has not refreshed a subscription yet). Copy the link and add it from the clipboard in the icon menu." \
      "Happ на этом Маке не найден (или ещё ни разу не обновлял подписку). Скопируйте ссылку и добавьте её из буфера в меню значка."
  else case $($PY $D/make-config.py --happ-why "$LOG" 2>/dev/null) in
    links)
      t "The link in Happ does not fit: only plain https:// links work. Ask your provider for one, copy it and add it from the clipboard in the icon menu." \
        "Ссылка в Happ не подходит: нужна обычная https://. Возьмите её у провайдера, скопируйте и добавьте из буфера в меню значка." ;;
    format)
      t "Could not read Happ's log: this version of Happ may write it differently. Copy the link and add it from the clipboard in the icon menu." \
        "Не удалось прочитать журнал Happ: возможно, в этой версии он устроен иначе. Скопируйте ссылку и добавьте её из буфера в меню значка." ;;
    *)
      t "Happ has no subscription link in its log yet. Refresh the subscription in Happ and try again. Or copy the link and add it from the clipboard in the icon menu." \
        "В журнале Happ пока нет ссылки подписки. Обновите подписку в Happ и попробуйте снова. Или скопируйте ссылку и добавьте её из буфера в меню значка." ;;
  esac; fi
  exit 4
fi

# one line per subscription: "ЛИМОН · sub.example.com · 9 servers · 14.12 22:53 [· used now]"
labels=()
for s in $subs; do
  f=("${(@ps:\t:)s}")
  l="${f[5]:+${f[5]} · }${f[2]}"
  [[ -n ${f[3]} ]] && l+=" · $(nservers ${f[3]})"
  l+=" · ${f[4]}"; (( ${f[6]:-0} )) && l+=" · $(t 'used now' 'используется сейчас')"
  labels+=("$l")
done

pick=0   # index into subs
if [[ $mode == terminal ]]; then
  if (( $#subs == 1 )); then
    print -r -- "   $(t 'Found in Happ' 'Нашлась в Happ'): ${labels[1]}"
    read -r "?   $(t 'Use this subscription for Claude? [Y/n] ' 'Взять эту подписку для Claude? [Y/n] ')" a || exit 5
    [[ $a == [nN]* ]] && exit 5
    pick=1
  else
    t "   Found in Happ:" "   Нашлись в Happ:"
    for i in {1..$#labels}; do print -r -- "     $i. ${labels[$i]}"; done
    read -r "?   $(t "Which one for Claude? [1-$#labels, Enter = 1, n = none] " "Какую взять для Claude? [1-$#labels, Enter = 1, n — никакую] ")" a || exit 5
    [[ -z $a ]] && a=1
    [[ $a == <-> ]] && (( a >= 1 && a <= $#labels )) || exit 5
    pick=$a
  fi
else
  # labels go in as arguments, never into the script text: a provider's name cannot break the dialog
  title="Claude Tunnel"
  if (( $#subs == 1 )); then
    ans=$(/usr/bin/osascript - "$title" "$(t 'Found in Happ:' 'Нашлась в Happ:')" "${labels[1]}" \
          "$(t 'Use this subscription for Claude?' 'Взять эту подписку для Claude?')" "$(t Cancel Отмена)" "$(t Use Взять)" <<'EOF' 2>/dev/null
on run argv
  set r to display dialog (item 2 of argv) & return & return & (item 3 of argv) & return & return & (item 4 of argv) ¬
    buttons {item 5 of argv, item 6 of argv} default button 2 cancel button 1 with title (item 1 of argv)
  return button returned of r
end run
EOF
)
    [[ -n $ans && $ans == "$(t Use Взять)" ]] || exit 5
    pick=1
  else
    numbered=(); for i in {1..$#labels}; do numbered+=("$i. ${labels[$i]}"); done   # the same label twice stays apart
    ans=$(/usr/bin/osascript - "$title" "$(t 'Several subscriptions found in Happ. Which one should Claude use?' 'В Happ несколько подписок. Какую взять для Claude?')" \
          "$(t Use Взять)" "$(t Cancel Отмена)" "${numbered[@]}" <<'EOF' 2>/dev/null
on run argv
  set opts to items 5 thru -1 of argv
  set r to choose from list opts with title (item 1 of argv) with prompt (item 2 of argv) ¬
    default items {item 1 of opts} OK button name (item 3 of argv) cancel button name (item 4 of argv)
  if r is false then return "0"
  set x to item 1 of r
  repeat with i from 1 to count of opts
    if item i of opts is x then return i as text
  end repeat
  return "0"
end run
EOF
)
    [[ $ans == <-> ]] && (( ans >= 1 && ans <= $#labels )) || exit 5
    pick=$ans
  fi
fi

id=${${subs[$pick]}%%$'\t'*}
tmp=$(mktemp $D/.happ.XXXXXX) || exit 1
trap 'rm -f $tmp' EXIT
if ! $PY $D/make-config.py --happ-url "$id" $tmp "$LOG" 2>/dev/null; then
  t "That subscription is no longer in Happ's log. Try again." "Этой подписки больше нет в журнале Happ. Попробуйте ещё раз."; exit 4
fi
print -r -- "$(t 'Checking the subscription' 'Проверяю подписку'): ${labels[$pick]}"
$D/set-subscription.sh --file $tmp
