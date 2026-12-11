# ct_notify TITLE MESSAGE [apps]: a macOS notification from "Claude Tunnel" (its own name and icon). Sourced by the scripts.
# Never blocks the caller: the first time macOS asks for permission and the notifier waits for the answer.
# Without the notifier app (no Command Line Tools) or if it fails, falls back to a plain osascript notification.
# If the user switched notifications off for Claude Tunnel (exit 2), that choice is respected.
# With "apps", a click on the notification opens the "What goes through the tunnel" window.
ct_notify() {
  local bin="${D:-$HOME/.config/claude-tunnel}/Claude Tunnel.app/Contents/MacOS/claude-tunnel-notify"
  local fallback="display notification \"${2//\"/}\" with title \"${1//\"/}\""
  if [[ -x $bin ]]; then
    { "$bin" "$1" "$2" ${3:+--open=$3} || (( $? == 2 )) || /usr/bin/osascript -e "$fallback"; } &>/dev/null &!
  else
    /usr/bin/osascript -e "$fallback" &>/dev/null
  fi
}
