#!/bin/zsh
# Take the subscription from a VPN app on this Mac (Happ, Hiddify, v2rayN), so the user does not have to copy the
# link by hand. make-config.py reads it from the app's own files (--vpn-subs). The link itself is never shown or
# logged: the user sees the provider's name, site, server count and the app. Then it goes through
# set-subscription.sh --file, so it is saved only after it fetched and passed the checks.
#   import-vpn.sh             ask in macOS dialogs (menu): confirm the one found, or pick one of several
#   import-vpn.sh --terminal  the same questions in the terminal (install.sh)
#   import-vpn.sh --check     exit 0 if there is at least one subscription to take, ask nothing
# Exit: 0 accepted, 1 not accepted (the output says why), 4 nothing found, 5 cancelled
D=~/.config/claude-tunnel; PY=/usr/bin/python3; umask 077
source $D/i18n.sh
mode=dialog; [[ $1 == --terminal ]] && mode=terminal

subs=(${(f)"$($PY $D/make-config.py --vpn-subs 2>/dev/null)"})
[[ $1 == --check ]] && { (( $#subs )); exit; }
if (( ! $#subs )); then
  apps=(${(f)"$($PY $D/make-config.py --vpn-apps 2>/dev/null)"}); apps=${(j:, :)apps}
  # the clipboard item has different names with and without a subscription, so no name here
  if [[ -z $apps ]]; then
    t "No Happ, Hiddify or v2rayN with a subscription on this Mac. Copy the link and add it from the clipboard in the icon menu." \
      "На этом Маке нет Happ, Hiddify или v2rayN с подпиской. Скопируйте ссылку и добавьте её из буфера в меню значка."
  else case $($PY $D/make-config.py --vpn-why 2>/dev/null) in
    links)
      t "The link in $apps does not fit: only plain https:// links work. Ask your provider for one, copy it and add it from the clipboard in the icon menu." \
        "Ссылка в $apps не подходит: нужна обычная https://. Возьмите её у провайдера, скопируйте и добавьте из буфера в меню значка." ;;
    none)
      t "No subscription link in $apps yet. Refresh the subscription there and try again. Or copy the link and add it from the clipboard in the icon menu." \
        "В $apps пока нет ссылки подписки. Обновите там подписку и попробуйте снова. Или скопируйте ссылку и добавьте её из буфера в меню значка." ;;
    *)
      t "Could not read the subscriptions of $apps: this version may store them differently. Copy the link and add it from the clipboard in the icon menu." \
        "Не удалось прочитать подписки $apps: возможно, в этой версии они хранятся иначе. Скопируйте ссылку и добавьте её из буфера в меню значка." ;;
  esac; fi
  exit 4
fi

# one line per subscription: "ЛИМОН · sub.example.com · 9 servers · 14.12 22:53 · Happ [· used now]"
labels=()
for s in $subs; do
  f=("${(@ps:\t:)s}")
  l="${f[5]:+${f[5]} · }${f[2]}"
  [[ -n ${f[3]} ]] && l+=" · $(nservers ${f[3]})"
  l+="${f[4]:+ · ${f[4]}} · ${f[7]}"; (( ${f[6]:-0} )) && l+=" · $(t 'used now' 'используется сейчас')"
  labels+=("$l")
done

pick=0   # index into subs
if [[ $mode == terminal ]]; then
  if (( $#subs == 1 )); then
    print -r -- "   $(t 'Found' 'Нашлась'): ${labels[1]}"
    read -r "?   $(t 'Use this subscription for Claude? [Y/n] ' 'Взять эту подписку для Claude? [Y/n] ')" a || exit 5
    [[ $a == [nN]* ]] && exit 5
    pick=1
  else
    t "   Found:" "   Нашлись:"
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
    ans=$(/usr/bin/osascript - "$title" "$(t 'Subscription found on this Mac:' 'На этом Маке нашлась подписка:')" "${labels[1]}" \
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
    ans=$(/usr/bin/osascript - "$title" "$(t 'Several subscriptions found on this Mac. Which one should Claude use?' 'На этом Маке несколько подписок. Какую взять для Claude?')" \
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
tmp=$(mktemp $D/.vpnsub.XXXXXX) || exit 1
trap 'rm -f $tmp' EXIT
if ! $PY $D/make-config.py --vpn-url "$id" $tmp 2>/dev/null; then
  t "That subscription is no longer there. Try again." "Этой подписки там больше нет. Попробуйте ещё раз."; exit 4
fi
print -r -- "$(t 'Checking the subscription' 'Проверяю подписку'): ${labels[$pick]}"
$D/set-subscription.sh --file $tmp
