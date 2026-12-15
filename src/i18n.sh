# Interface language: English or Russian. Sourced by the other scripts.
# Override: echo ru > ~/.config/claude-tunnel/lang   (or en). Default: the first macOS preferred language.
CT_LANG=$(cat $HOME/.config/claude-tunnel/lang 2>/dev/null) || true
[[ $CT_LANG == (en|ru) ]] || CT_LANG=$(defaults read -g AppleLanguages 2>/dev/null | sed -n '2p' | tr -d ' "' | cut -c1-2)
[[ $CT_LANG == ru ]] || CT_LANG=en
# t "English text" "Русский текст" — prints the text in the interface language
t() { [[ $CT_LANG == ru ]] && print -r -- "$2" || print -r -- "$1"; }
# nservers N — "3 servers" / "3 сервера", with the right word form for the number
nservers() {
  case $CT_LANG:$1 in
    ru:*1[1-4])  print -r -- "$1 серверов" ;;
    ru:*1)       print -r -- "$1 сервер" ;;
    ru:*[2-4])   print -r -- "$1 сервера" ;;
    ru:*)        print -r -- "$1 серверов" ;;
    *:1)         print -r -- "$1 server" ;;
    *)           print -r -- "$1 servers" ;;
  esac
}
