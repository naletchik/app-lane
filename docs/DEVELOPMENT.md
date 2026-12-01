# For developers

## Architecture

```
Claude Desktop (window)  ──PAC──┐
Claude Code (Code tab)   ──HTTPS_PROXY──┤
                                        ▼
                     Xray 127.0.0.1:2080 (HTTP)
                       ├─ claude.ai, claude.com, anthropic.com, claudeusercontent.com, claude.site
                       │  + domains of the apps chosen in apps.txt (see APPS in make-config.py) + the user's sites.txt
                       │     └─► balancer: pinned server → backup (burst observatory, probe every 30 s)
                       └─ everything else ─► direct
                     Xray 127.0.0.1:2083 (SOCKS5) ─► everything via the server (subscription fetch when the provider's site is blocked, Telegram)
Xray's outbound sockets are bound to the physical interface (sockopt.interface) → they bypass the VPN app's TUN.
Server names resolve through Xray's own DNS (8.8.8.8, 1.1.1.1), not the VPN app's fake-ip DNS.
```

launchd agents (`~/Library/LaunchAgents/local.claude-tunnel.*.plist`):

| Agent | What it does |
|---|---|
| `proxy` | `run.sh`: puts the current physical interface into the config and starts Xray (KeepAlive) |
| `pac` | `python3 -m http.server` on 127.0.0.1:2081 serves `proxy.pac` |
| `env` | `launchctl setenv HTTPS_PROXY/HTTP_PROXY/NO_PROXY` at login |
| `update` | `update.sh` at login and every 6 hours |
| `watch` | `watch.sh`: auto-reconnect (KeepAlive loop, see below) |

## Files

| File | Purpose |
|---|---|
| `get.sh` | One-command installer: Homebrew if missing, downloads the `main` tarball, runs `install.sh` with the keyboard as stdin |
| `install.sh` | Installs dependencies and files into `~/.config/claude-tunnel`, sets up SwiftBar, walks through subscription → turn on → restart Claude |
| `src/i18n.sh` | `t "English" "Русский"`: interface language from `~/.config/claude-tunnel/lang` or the first macOS language |
| `src/make-config.py` | Builds the Xray config from the subscription (`--check-sub FILE`, `--out FILE`), drops unsupported regions, honours `pinned.txt`. Also the PAC (`--pac FILE`), the app and site lists for the menu (`--apps`, `--sites`), and `--norm-site` / `--covered` for "Add your own site" (strict domain check, so nothing else gets into the PAC). The `APPS` table is the one place with each app's domains |
| `src/update.sh` | Refreshes the subscription and config (`--rebuild`: config and PAC only, after an app toggle): validation before replacing, last working copy, rollback on a failed start, lock against parallel runs. Log is English |
| `src/run.sh` | Entry point of the `proxy` agent; writes the interface it used to `run.iface` (its mtime = Xray start time) |
| `src/watch.sh` | Entry point of the `watch` agent. Every 5 s: physical interface differs from `run.iface` → restart Xray; the Mac woke (loop step took > 35 s) or the network came back after a drop → restart Xray once a default route exists, unless Xray already started after the drop (stale server connections could hang requests); every 60 s `claude.ai/cdn-cgi/trace` through Xray, two failures while `captive.apple.com` answers directly → restart, with backoff 60 s → 10 min. At most one restart per 15 s. Log `logs/watch.log` (trimmed to 200 lines). All code is in `main()` so `install.sh` can overwrite the file while it runs |
| `src/set-subscription.sh` | New subscription link from the clipboard; saved only after a successful check |
| `src/enable.sh`, `src/disable.sh` | On and off: agents, system PAC, env; saves and restores the previous settings; the state survives a reboot |
| `src/pin.sh` | Pins the main and backup server |
| `src/status.sh` | Tunnel state in the terminal |
| `src/menubar/claude-tunnel.30s.sh` | SwiftBar plugin: icon and menu. The icon is the logo's arch (`~/.config/claude-tunnel/icons/{green,yellow,red,off}.png`, base64): all good and off are `templateImage` (macOS paints them like system icons; off is a dim arch without the light), warning and error are amber and red `image`. Color only when attention is needed. A colored circle if the files are missing |
| `src/menubar-action.sh` | Menu button actions |
| `src/notify.sh` | `ct_notify TITLE MESSAGE`: notification from "Claude Tunnel"; falls back to `osascript` without the notifier app |
| `src/notifier/` | `main.swift` + `build.sh`: `install.sh` builds `~/.config/claude-tunnel/Claude Tunnel.app` (UserNotifications, ad-hoc signed, own icon) with `swiftc` |
| `assets/logo.svg` | Logo; `tools/build-icons.sh` regenerates `logo.png`, `ClaudeTunnel.icns` and the menu bar status icons `assets/menubar/*.png` (36 px at 18 pt; `assets/menubar/dark/` holds white copies of the template icons for the README in dark theme; `install.sh` copies them to `~/.config/claude-tunnel/icons`, outside the SwiftBar plugin folder) (macOS 14+) |
| `~/.config/claude-tunnel/pac/proxy.pac` | Generated (install, every update): Claude + chosen apps → 127.0.0.1:2080, no DIRECT fallback (fail-closed); written only together with a config that passed `xray run -test` |
| `launchd/*.plist.in` | Agent templates (`install.sh` fills in `__DIR__`) |

State and secrets (not in the repo): `~/.config/claude-tunnel/{subscription.url, sub.cache, config.json, pinned.txt, apps.txt, sites.txt, lang, run.iface, *-backup.tsv, logs/}`, mode 0600.

## Acceptance criteria and test results

| # | Criterion | Result (macOS 15, Happ, provider with VLESS+xhttp+Reality) |
|---|---|---|
| 1 | Claude works with the VPN on | ✅ |
| 2 | Claude works with the VPN off | ✅ direct exit `RU`, Claude through the tunnel |
| 3 | Toggling the VPN does not break anything | ✅ 90/90 requests succeeded while Happ was turned on and off |
| 4 | The exit is always in a supported country and stable | ✅ |
| 5 | Other sites work as before | ✅ |
| 6 | Works after a reboot | ⏳ only the agents' off/on cycle was tested |
| 8 | Reconnects after a network change, sleep or drop | ⏳ watch agent started and verified on a live install; sleep and Wi-Fi off/on not yet tested end to end |
| 7 | Turns off with one command and restores settings | ✅ |

Pinning: after two restarts the exit stayed the same; 40/40 requests right after a restart went through the main server. Failover to the backup on a real failure of the main server has not been tested.

## Decisions and trade-offs

- **Xray, not sing-box:** many providers run servers on the `xhttp` transport, which sing-box lacks.
- **Xray JSON subscriptions:** fetched with the `Happ/2.0` User-Agent. Subscriptions that only return `vless://` links are not supported yet.
- **The interface is detected when Xray starts:** `watch.sh` restarts Xray when it changes, after wake and after a network drop. A polling loop rather than SystemConfiguration notifications: no compiled helper, and it also catches sleep and a dead tunnel.
- **PAC:** if the PAC file is unavailable when Claude Desktop starts, Chromium goes direct. Possible in the first seconds after login.
- **Other Code-tab traffic** (git, npm) goes direct while the tunnel is on, bypassing the VPN app.
- **Other AI apps go by domain, not by process.** An app's domains go to the tunnel for every program (browsers too). Electron apps (Codex, Antigravity, bb) follow the system PAC; their CLI parts (codex-cli, Antigravity's language_server, bb's agents with `--use-env-proxy`) follow `HTTPS_PROXY`, which already points at Xray for every GUI app, so Xray's routing decides. For Google the set is the Antigravity/Gemini API hosts only; sign-in (`accounts.google.com`, `oauth2.googleapis.com`) stays direct because routing all of Google would move Search, YouTube and Gmail too. The menu's region check stays about Claude.
- **Ports 2080/2083 have no auth:** reachable only by local programs.

## Roadmap

- Subscriptions with `vless://` / `trojan://` / `ss://` links (base64).
- Several subscriptions (a backup provider) and your own servers.
- Optional Xray access log.
- A separate Telegram entry with calls (UDP).

## Checks

```bash
for f in get.sh install.sh uninstall.sh src/*.sh src/menubar/*.sh; do zsh -n $f; done
python3 -m py_compile src/make-config.py
```
