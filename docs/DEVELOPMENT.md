# For developers

## Architecture

```
Claude Desktop (window)  ──PAC──┐
Claude Code (Code tab)   ──HTTPS_PROXY──┤
                                        ▼
                     Xray 127.0.0.1:2080 (HTTP)
                       ├─ claude.ai, claude.com, anthropic.com, claudeusercontent.com, claude.site
                       │  + domains of the apps chosen in apps.txt (see APPS in make-config.py) + the user's sites.txt
                       │     └─► balancer: pinned server → backup (burst observatory, probe every 30 s; with a pin only these two are probed)
                       └─ everything else ─► direct (normal system routing: the VPN app's TUN when it is on)
                     Xray 127.0.0.1:2083 (SOCKS5) ─► everything via the server (subscription fetch when the provider's site is blocked, Telegram)
Connections to the servers are bound to the physical interface (sockopt.interface) → they bypass the VPN app's TUN.
Server names resolve through Xray's own DNS (8.8.8.8, 1.1.1.1, tag dns-internal → outbound direct-nic, also bound),
not the VPN app's fake-ip DNS. The plain "direct" outbound is NOT bound: HTTPS_PROXY sends every GUI program to Xray,
and a bound direct would move all their traffic off the VPN to the real IP.
Leak guard (optional, root): pf anchor com.apple/claude-tunnel refuses 160.79.104.0/21 and 2607:6bc0::/48 (Anthropic)
while ~/.config/claude-tunnel/leakguard.on exists (enable.sh creates it, disable.sh removes it).
```

launchd agents (`~/Library/LaunchAgents/local.claude-tunnel.*.plist`):

| Agent | What it does |
|---|---|
| `proxy` | `run.sh`: puts the current physical interface into the config and starts Xray (KeepAlive) |
| `pac` | `python3 -m http.server` on 127.0.0.1:2081 serves `proxy.pac` |
| `env` | `launchctl setenv HTTPS_PROXY/HTTP_PROXY/NO_PROXY` at login |
| `update` | `update.sh` at login and every 6 hours |
| `watch` | `watch.sh`: auto-reconnect (KeepAlive loop, see below) |

LaunchDaemon (root, optional): `/Library/LaunchDaemons/local.claude-tunnel.leakguard.plist` runs
`/Library/Application Support/claude-tunnel/leakguard.sh` at boot, every 30 s and when the flag file changes.

## Files

| File | Purpose |
|---|---|
| `get.sh` | One-command installer: Homebrew if missing, downloads the `main` tarball (unpacked with `--strip-components 1`, so the repo name does not matter), runs `install.sh` with the keyboard as stdin |
| `install.sh` | Installs dependencies and files into `~/.config/claude-tunnel`, sets up SwiftBar, walks through subscription → turn on → restart Claude. On a re-install (config and cached subscription present) runs `update.sh --wait --rebuild`, so changed domain lists reach the PAC and Xray at once; if that fails, the working config stays, the user is told, and the install goes on |
| `src/i18n.sh` | `t "English" "Русский"`: interface language from `~/.config/claude-tunnel/lang` or the first macOS language. `nservers N`: "3 servers" / "3 сервера" with the right word form |
| `src/make-config.py` | Builds the Xray config from all subscriptions (`--check-sub FILE`, `--out FILE`; `--subs` lists the slots with their server counts), drops unsupported regions, honours `pinned.txt`. Also the PAC (`--pac FILE`), the app and site lists for the menu (`--apps`, `--sites`), `--norm-site` / `--covered` for "Add your own site" (strict domain check, so nothing else gets into the PAC), `--catalog` (JSON for the window: on/off, installed path, last check, own sites) and `--probe` (see below). The `APPS` table is the one place with each app's name, domains, bundle ids and probe URL. `--vpn-apps` / `--vpn-subs` / `--vpn-why` / `--vpn-url ID FILE` read the subscriptions of Happ, Hiddify and v2rayN (see below) |
| `src/check-apps.sh` | Runs `make-config.py --probe` for the installed and chosen apps, logs one summary line to `update.log`, and notifies once per app (`probe-notified.txt`) when an installed app that is off works only through the tunnel. `--quiet`: no notification (the window's "Check now"). Runs only on the user's request (the window's "Check now"): the direct side comes from the real IP, visible to the ISP and the services, so it is never scheduled. The probe sends a plain Safari User-Agent |
| `src/update.sh` | Refreshes every subscription slot on its own and the config (`--rebuild`: config and PAC only, after an app toggle or an upgrade, exit 1 if not applied, 75 if another update is still running; `--candidate FILE --slot N`: a new link for slot N): validation before replacing, last working copy, rollback on a failed start, lock against parallel runs. Log is English |
| `src/run.sh` | Entry point of the `proxy` agent; writes the interface it used to `run.iface` (its mtime = Xray start time) |
| `src/watch.sh` | Entry point of the `watch` agent. Every 5 s: physical interface differs from `run.iface` → restart Xray; the Mac woke (loop step took > 35 s) or the network came back after a drop → once the internet works, check the tunnel (5 s) and restart Xray only if it does not answer, unless Xray already started after the drop; another card → restart at once; every 60 s `claude.ai/cdn-cgi/trace` through Xray, two failures while `captive.apple.com` answers directly → restart, with backoff 60 s → 10 min. At most one restart per 15 s. Log `logs/watch.log` (trimmed to 200 lines). All code is in `main()` so `install.sh` can overwrite the file while it runs |
| `src/set-subscription.sh` | New subscription link from the clipboard (`--file F`: from a file instead, used by `import-vpn.sh`); saved only after a successful check. `--add`: an extra provider in the lowest free slot N ≥ 2, refused if the same link is already there; replacing the main one is refused if that link is already an extra slot |
| `src/import-vpn.sh` | "Take the subscription from Happ / Hiddify / v2rayN": reads the links from those apps' own files (see below), asks which one (macOS dialog from the menu, `--terminal` in the installer; `--check` only tells whether there is one), then hands the link to `set-subscription.sh --file`. Never prints the link |
| `src/remove-subscription.sh` | Lists the slots; `N` removes extra slot N (both files), drops its `PN-` lines from `pinned.txt` and rebuilds |
| `src/enable.sh`, `src/disable.sh` | On and off: agents, system PAC, env; saves and restores the previous settings; the state survives a reboot |
| `src/vpn-dns.sh` | Sourced by both: `vpn_dns_save` / `vpn_dns_restore` keep the DNS of a connected work VPN when the system proxy changes (see Decisions) |
| `src/pin.sh` | Pins the main and backup server |
| `src/leakguard-setup.sh` | `install` / `remove` / `status` of the leak guard. Install fills the templates from `src/leakguard/` (copied to `~/.config/claude-tunnel/leakguard/`) into a temp folder and copies them root-owned with `install -o root` through the macOS password dialog (`osascript … with administrator privileges`, paths passed as argv). `status` reads the state file the daemon writes (`on` / `failed` / `idle`): users cannot query pf, and a test connection to Anthropic would itself leak |
| `src/leakguard/` | `leakguard.sh` (root runtime: loads or flushes the anchor by the flag, enables pf with `-E` if off, writes `state`), `leakguard.pf.conf` (`block return out quick` to Anthropic's ranges), the LaunchDaemon template. The root script only tests whether the flag exists and never runs or reads user files |
| `src/status.sh` | Tunnel state in the terminal |
| `src/menubar/claude-tunnel.30s.sh` | SwiftBar plugin: icon and menu. The icon is the logo's arch (`~/.config/claude-tunnel/icons/{green,yellow,red,off}.png`, base64): all good and off are `templateImage` (macOS paints them like system icons; off is a dim arch without the light), warning and error are amber and red `image`. Color only when attention is needed. Notifications wait for the same trouble (no answer, or working through the backup) in 3 checks in a row over ~1 min (`.menubar-streak`; a gap over 90 s, i.e. sleep, resets it); until then no answer shows as `checking` (amber). `offline` (no internet past the proxy either; red) never notifies. `.menubar-state` is the last state the user was told about, so "back to normal" comes only after an alarm. A colored circle if the files are missing. The menu is native-looking: SF Symbols (`sfimage=`) instead of emoji so icons line up, native checkmarks (`checked=true`), a bold header and one colored status line, then info rows that open their own actions (server → pick the main one, subscription → update / new link, apps), then tunnel actions, then help. Rows say what something gives, not internals: the subscription row shows the server count (the update time sits in its submenu; staleness turns the icon yellow); no row for the VPN app (it never affects Claude, so it was noise); hints go into `tooltip=`, not grey lines. SwiftBar's own submenu and "Updated N ago" are hidden (`hideSwiftBar`, `hideLastUpdated`): the menu is the tunnel's, not SwiftBar's. Info rows carry an explicit light/dark text color, because SwiftBar greys out rows without an action |
| `src/menubar-action.sh` | Menu button actions; also what the window calls (`app ID`, `site-add DOMAIN`, `site-del DOMAIN`), and `window` opens the window |
| `src/notify.sh` | `ct_notify TITLE MESSAGE [apps]`: notification (with `apps` a click opens the window) from "Claude Tunnel"; falls back to `osascript` without the notifier app |
| `src/notifier/` | `main.swift`, `AppsWindow.swift` + `build.sh`: `install.sh` builds `~/.config/claude-tunnel/Claude Tunnel.app` (ad-hoc signed, own icon) with `swiftc` for macOS 11+. Three modes in one binary: post a notification (`TITLE MESSAGE [--open=apps]`), the "What goes through the tunnel" window (`--apps`; SwiftUI in an AppKit window; Claude's switch is the tunnel itself and calls `menubar-action.sh on` / `off`; an orange mark = last check says blocked and the app is off), and a launch by a click on a notification (opens the window if the notification asked for it). One window at a time: `.window.pid`, a second launch sends SIGUSR1 to bring it forward. The window only reads `make-config.py --catalog` and changes things through `menubar-action.sh`, so the checks and rollback of the menu apply to it too. Without Command Line Tools there is no app: the menu keeps the full catalog as checkmarks |
| `assets/logo.svg` | Logo; `tools/build-icons.sh` regenerates `logo.png`, `ClaudeTunnel.icns` and the menu bar status icons `assets/menubar/*.png` (36 px at 18 pt; `assets/menubar/dark/` holds white copies of the template icons for the README in dark theme; `install.sh` copies them to `~/.config/claude-tunnel/icons`, outside the SwiftBar plugin folder) (macOS 14+) |
| `~/.config/claude-tunnel/pac/proxy.pac` | Generated (first install, every update): Claude + chosen apps → 127.0.0.1:2080, no DIRECT fallback (fail-closed); written only together with a config that passed `xray run -test` |
| `launchd/*.plist.in` | Agent templates (`install.sh` fills in `__DIR__`) |

State and secrets (not in the repo): `~/.config/claude-tunnel/{subscription.url, sub.cache, sub-N.url, sub-N.cache, config.json, pinned.txt, apps.txt, sites.txt, probe.json, probe-notified.txt, .window.pid, lang, run.iface, *-backup.tsv, logs/}`, mode 0600.

## Taking the subscription from a VPN app

Where the apps keep their links (macOS; Happ checked on a real install, the other two against their source code and
test databases only, December 2026: Hiddify 5.9.15, v2rayN 7.25.6):

| App | File | Link, name, last refresh, servers |
|---|---|---|
| Happ (`com.happ.www`) | `~/Library/Application Support/Happ/logs/subscription_log.txt` (log, about 1 MB, trimmed from the front) | from the lines below |
| Hiddify (`apple.hiddify.com`, before: `app.hiddify.com`) | `~/Library/db.sqlite` (directly in `~/Library`) | `profile_entries`: `url` (empty for local profiles), `name`, `last_update` (ISO text), no server count |
| v2rayN (`2dust.v2rayN`) | `~/Library/Application Support/v2rayN/guiConfigs/guiNDB.db` | `SubItem`: `Url`, `Remarks`, `UpdateTime` (unix; v2rayN sets it only on scheduled auto-updates, so without them there is no date and the entry goes below dated ones), servers counted in `ProfileItem` by `Subid` |

```
[14.12.2026 22:53:58] Subscription #-1799551133 starting update from: https://…
[14.12.2026 22:53:58] [UPDATE][INFO] <provider's name> fetching subscription from <host>
[14.12.2026 22:53:58] Subscription #-1799551133 updated successfully: 3 servers imported/updated
```

- `--vpn-apps` only checks that the files exist (the menu asks every 30 s). `~/Library/db.sqlite` is a generic name, so
  it counts only next to other traces of Hiddify (its support folder or the app).
- Databases are read from a private temporary copy (with `-wal`), so nothing is created or locked next to the app's own.
- The App Store build of Hiddify is sandboxed (`~/Library/Containers/…`): reading it would make macOS ask about access
  to another app's data, so it is not covered.
- `--vpn-subs` takes the latest link of each subscription, drops anything that is not plain `https://` with a clean host
  (and links with quotes, spaces or backslashes), and merges the same link found twice. Those refreshed within 5 minutes
  of the newest refresh go first, by server count (an app refreshes all its subscriptions at once, so order within a
  round means nothing); the others, perhaps no longer used, go below, newest first. It prints an id (a hash of the
  link), host, servers, date, name, "is the main subscription now" and the app, never the link; the provider's name is
  cut to printable text without quotes. `--vpn-url ID FILE` writes only the chosen link, to a 0600 file.
- The dialog gets its labels as `osascript` arguments, not inside the script text. The link then takes the normal path
  (`update.sh --candidate`: fetch, `--check-sub`, `xray run -test`, rollback).
- If nothing is found, the user gets the reason from `--vpn-why` (no link yet, no plain https link, unknown format) and
  the clipboard fallback. A new app = one reader in `make-config.py` returning (link, name, servers, time) and a line in
  `vpn_apps()`. Streisand is not covered yet.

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
- **Several providers = numbered slots.** Slot 1 is the main subscription (`subscription.url` / `sub.cache`, server names as the provider gives them, so old pins keep working). Extra slots N ≥ 2 live in `sub-N.url` / `sub-N.cache`; their servers are named `PN-<name>`, so two providers with a "Germany-1" never clash and a pin always names one provider's server. Slot numbers never shift (a new one takes the lowest free number), so pins survive removing another slot. Each slot is fetched and validated on its own; a failure keeps that slot's last working copy. Log lines: the main slot keeps `Subscription updated` / `WARNING: subscription update failed` (the menu's "not updated for a day" warning watches only these); extra slots log `Extra subscription N updated` / `WARNING: extra subscription N update failed`, shown as ⚠️ in the menu's Subscriptions submenu. A cache without its `.url` is ignored.
- **Two subscription formats**, both fetched with the `Happ/2.0` User-Agent (some providers answer 502 to other clients): Xray JSON (a list of profiles; balancer/AUTO profiles skipped) and share links (`vless://`, `trojan://`, one per line, plain or base64). Links are turned into outbounds by `link_outbound()`: tcp/raw, ws, httpupgrade, xhttp/splithttp (the `extra` JSON and `x_padding_bytes` go to `xhttpSettings.extra`), grpc; security none/tls/reality. kcp, quic, tcp header obfuscation and `ss://` are skipped, and so are links Xray 26 would reject (`allowInsecure`, vless or trojan without tls/reality, a non-UUID id, a bad reality key, an unknown xhttp mode), because one rejected outbound fails `xray run -test` for the whole config; an unknown `fp` is dropped. Links from one host that differ only in transport are kept as separate servers. Names from links get flags turned into country codes and keycaps into digits (`🇩🇪1️⃣-x` → `DE1-x`); JSON names are left as they were so existing pins stay valid. `set-subscription.sh` strips Happ's `happ://add/` wrapper; `happ://crypt…` is refused. `tests/sample-links.txt` is a fake base64 link subscription for CI.
- **The interface is detected when Xray starts:** `watch.sh` restarts Xray when it changes, after wake and after a network drop. A polling loop rather than SystemConfiguration notifications: no compiled helper, and it also catches sleep and a dead tunnel.
- **PAC:** if the PAC file is unavailable when Claude Desktop starts, Chromium goes direct. Possible in the first seconds after login. The leak guard turns that into a connection error.
- **Leak guard by IP range, not by process:** Anthropic's own services (claude.ai, claude.com, anthropic.com, the API) answer from 160.79.104.0/21. Xray never dials it (it dials the VPN servers), so a pf rule on the range blocks only leaks. Third-party services that Claude Desktop also contacts (CDNs, analytics on Cloudflare/AWS) are not covered: Anthropic does not see the real IP through them, the vendors may. If Anthropic moves to other ranges the rule has to follow. Not covered: a VPN app with fake-ip DNS (the destination pf sees is 198.18.x, and the VPN app dials Anthropic itself). The rule is system-wide, so other user accounts on the Mac lose direct access to Claude while it is active. Install passes the root script as text (`sh -c`) and copies the staged files root-owned, checking their SHA-256 (computed before the password dialog, passed as argv), so a staged file swapped in between is refused. A program already running as the user could still change the templates before that; the guard protects against leaks, not against malware on the account. pf is enabled with `pfctl -E` and left enabled on removal (Apple's own ruleset is harmless).
- **Non-tunnel traffic follows normal routing.** Since `HTTPS_PROXY` points every GUI program (Terminal included) at Xray, the `direct` outbound is unbound, so git, brew and others keep going through the VPN app when it is on.
- **Work VPN DNS (Continent ZTN).** That client writes its DNS only into the live `Setup:/Network/Service/<id>/DNS` key; `preferences.plist` keeps the user's own servers. Any `networksetup` write makes macOS re-apply the saved file, so the corporate DNS vanished on every tunnel on/off. Now both scripts write only when a setting really changes. When it does, live DNS that differs from the saved one and is routed through a VPN interface (`utun`, `ppp`, …) is remembered, and if it was dropped, put back with `scutil`. That needs root, so macOS asks for the password; on Cancel the user is told to reconnect the VPN. `networksetup -setdnsservers` needs no password but would save corporate DNS permanently. The root command gets only validated addresses and names, and re-checks the route, so DNS of a VPN that went down meanwhile is not restored.
- **Subscriptions are https only** (`--proto "=https" --proto-redir "=https"`, quoted: in zsh a bare `=https` is equals expansion and fails, 5 MB cap); an old http link stops updating with a warning in `update.log` and keeps the last working copy.
- **Other AI apps go by domain, not by process.** An app's domains go to the tunnel for every program (browsers too). Electron apps (Codex, Antigravity, bb) follow the system PAC; their CLI parts (codex-cli, Antigravity's language_server, bb's agents with `--use-env-proxy`) follow `HTTPS_PROXY`, which already points at Xray for every GUI app, so Xray's routing decides. For Google the set is the Antigravity/Gemini API hosts only; sign-in (`accounts.google.com`, `oauth2.googleapis.com`) stays direct because routing all of Google would move Search, YouTube and Gmail too. YouTube is its own entry: it needs `googlevideo.com` (the video stream) next to `youtube.com`, so adding only `youtube.com` as an own site opens the page without video. The menu's region check stays about Claude.
- **Apps are matched by bundle id, routed by domain.** The window shows a catalog entry as "on this Mac" when an `.app` in `/Applications`, `/Applications/Utilities` or `~/Applications` has one of its bundle ids (a trailing `.` is a prefix, for JetBrains IDEs). Routing stays by domain (see above): an app that ignores the system proxy settings cannot be helped. Domains of non-AI services are copied from v2fly/domain-list-community (geosite) by hand, not fetched at run time, so a change upstream cannot add domains to the PAC by itself.
- **Probe ("works without the tunnel?"):** each entry has a probe URL fetched twice: directly over the physical interface (`IP_BOUND_IF`, name resolved by a hand-made DNS query to 8.8.8.8 / 1.1.1.1 over that interface, so neither the VPN app's TUN nor its fake-ip DNS is involved) and through the SOCKS inbound 2083 (everything via the server). Only HTTP status codes are kept. Only `blocked` shows a mark and sends a notification, so it needs clear evidence: direct fails (after one retry) while the tunnel answers and a control URL (apple.com's captive-portal page) works directly; or direct gives 403/451 and the tunnel something else (OpenAI 403 vs 401); or direct redirects and the tunnel serves 2xx (Spotify 302 vs 200). Same status on both sides → `ok`, except the same 403/451 → `unknown`; tunnel down or anything else → `unknown`. A service that shows a country block with 200 (Gemini) is not detected: a known blind spot.
- **Ports 2080/2083 have no auth:** reachable only by local programs.

- **No restart on every wake.** A closed Mac wakes by itself about every 15 minutes; restarting Xray each time cut live connections and often sent Claude through the backup for a moment (the balancer has no measurements right after a start). The price: after a real wake some old connections may hang until keepalive drops them; `watch.sh` checks again 20 s later and restarts after two failures.

## Roadmap

- "Find the addresses" for apps that are not in the catalog: record which domains an app opens while it runs (all traffic through Xray with an access log for a minute, matched to the app's connections by local port with `lsof`).

- `ss://` (Shadowsocks) links.
- Your own servers (a single `vless://` link without a subscription).
- Optional Xray access log.
- A separate Telegram entry with calls (UDP).

## Checks

```bash
for f in get.sh install.sh uninstall.sh src/*.sh src/menubar/*.sh; do zsh -n $f; done
python3 -m py_compile src/make-config.py
```
