#!/bin/zsh
# Remove an extra subscription (another provider) and its servers. The main subscription cannot be removed
# here: replace it with set-subscription.sh.
#   remove-subscription.sh      list the subscriptions
#   remove-subscription.sh N    remove subscription N (2, 3, …)
D=~/.config/claude-tunnel; umask 077
source $D/i18n.sh
if [[ -z $1 ]]; then
  /usr/bin/python3 $D/make-config.py --subs | while IFS=$'\t' read -r n k; do
    (( n == 1 )) && print "1: $(t main основная) ($k $(t servers серверов))" || print "$n: P$n-… ($k $(t servers серверов))"
  done
  exit 0
fi
[[ $1 == <2-> && -e $D/sub-$1.url ]] || { t "No extra subscription $1." "Дополнительной подписки $1 нет."; exit 1; }
rm -f $D/sub-$1.url $D/sub-$1.cache
# a pinned server of that provider is gone too: drop it, so the menu does not show a server nobody uses
if [[ -f $D/pinned.txt ]]; then
  grep -v "^P$1-" $D/pinned.txt > $D/pinned.txt.tmp.$$; mv $D/pinned.txt.tmp.$$ $D/pinned.txt
  [[ -s $D/pinned.txt ]] || rm -f $D/pinned.txt
fi
$D/update.sh --wait --rebuild; rc=$?
(( rc == 75 )) && { t "Removed, but another update is running: the server list changes in a few minutes." "Удалена, но идёт другое обновление: список серверов сменится через несколько минут."; exit 0; }
t "Subscription $1 removed." "Подписка $1 удалена."
