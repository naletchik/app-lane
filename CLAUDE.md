# app-lane (formerly claude-tunnel)

The repo was renamed; installed paths, launchd labels and the app name still use `claude-tunnel` / "Claude Tunnel".

macOS tool: a separate Xray tunnel just for Claude Desktop (and chosen AI apps), independent of the user's VPN app. Servers come from the user's own VPN subscription. Public repo: `naletchik/app-lane`.

Read before working:
- `docs/DEVELOPMENT.md` — architecture, every file's purpose, decisions and trade-offs, roadmap. Keep it updated when behaviour or files change.
- `README.md` (EN) and `docs/ru/README.md` (RU), `TROUBLESHOOTING.md` and `docs/ru/TROUBLESHOOTING.md` — user docs.

## Key facts

- Source lives in `src/`; `install.sh` copies it into `~/.config/claude-tunnel` and sets up launchd agents (`launchd/*.plist.in`) and the SwiftBar menu. A change in `src/` takes effect locally only after `./install.sh` (re-running keeps subscription, pinned server, on/off state).
- `get.sh` installs from the `main` tarball on GitHub: **pushing to `main` ships to users immediately.**
- `src/make-config.py` builds the Xray config and PAC. The `APPS` table there is the single source of each app's domains.
- Ports: 2080 HTTP proxy (Xray), 2081 PAC server, 2083 SOCKS5.
- Fail-closed: the PAC has no DIRECT fallback; a config is written only if `xray run -test` passes.
- Runtime state and secrets (subscription URL, sub.cache, config.json, …) live in `~/.config/claude-tunnel`, never in the repo (see `.gitignore`). Never print or commit the subscription URL.

## Conventions

- Shell scripts are zsh. UI strings are bilingual via `t "English" "Русский"` from `src/i18n.sh`; logs are English.
- User docs exist in EN and RU — change both together.
- Plain, non-technical language in user-facing text (target users are not developers).
- Commits: no Claude co-author / attribution lines.
- Parallel work: one task per session, in its own worktree branch, merged into `main`.

## Checks (same as CI, `.github/workflows/check.yml`)

```bash
for f in get.sh install.sh uninstall.sh src/*.sh src/menubar/*.sh src/leakguard/*.sh; do zsh -n "$f"; done
python3 -m py_compile src/make-config.py
python3 src/make-config.py --check-sub tests/sample-subscription.json
python3 src/make-config.py --check-sub tests/sample-links.txt
```
