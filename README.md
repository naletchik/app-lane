<p align="center">
  <img src="assets/hero.svg" alt="app-lane: per-app routing for macOS" width="100%" />
</p>

<p align="center">
  <strong>Language:</strong>
  <a href="README.md">English</a> |
  <a href="docs/ru/README.md">Русский</a>
</p>

<p align="center">
  <a href="https://github.com/naletchik/app-lane/actions/workflows/check.yml"><img src="https://github.com/naletchik/app-lane/actions/workflows/check.yml/badge.svg" alt="CI" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT license" /></a>
  <img src="https://img.shields.io/badge/platform-macOS-000000?logo=apple&logoColor=white" alt="macOS" />
  <img src="https://img.shields.io/badge/engine-Xray-E07856" alt="Xray" />
  <a href="https://github.com/naletchik/app-lane"><img src="https://img.shields.io/github/stars/naletchik/app-lane?style=flat" alt="GitHub stars" /></a>
</p>

<p align="center"><a href="#install-in-3-minutes">Jump to install ↓</a></p>

# app-lane

**Per-app routing for your Mac: the apps and sites you choose use one steady route, everything else goes as usual.**

You decide what goes through your own server: Claude Desktop is set up out of the box, other apps and sites are added with a switch. The rest of your traffic is not touched. It is controlled from an icon in the menu bar.

```text
Chosen apps and sites ──► app-lane (on your Mac) ──► a server from your subscription ──► the service
Everything else ──► as usual
```

## Why

System-wide network tools send all traffic one way. When only a few work apps need a fixed route, that is more than you want: every reconnect or server change interrupts long replies and open sessions.

app-lane runs next to your usual network setup, takes servers from **your own subscription** and keeps one permanent route for the chosen apps only.

| What you get | How |
|---|---|
| ✅ **Only what you chose** | Routing goes by the service's addresses; the rest of the internet is untouched |
| ✅ A **stable connection** | The route does not depend on other network apps on the Mac. Tested: 90/90 requests succeeded while a VPN app was being switched on and off |
| ✅ A **permanent address** | You pick a main server and a backup one |
| ✅ **Predictable when it fails** | If the route is down, the app gets a connection error instead of silently going another way |
| ✅ A **menu bar icon** tells you what to do | The tunnel arch from the logo: plain like the other icons when all is well, colored when something needs attention (<picture><source media="(prefers-color-scheme: dark)" srcset="assets/menubar/dark/green.png"><img src="assets/menubar/green.png" width="18" alt="green"></picture> <img src="assets/menubar/yellow.png" width="18" alt="yellow"> <img src="assets/menubar/red.png" width="18" alt="red"> <picture><source media="(prefers-color-scheme: dark)" srcset="assets/menubar/dark/off.png"><img src="assets/menubar/off.png" width="18" alt="off"></picture>) and step-by-step buttons when something breaks |
| ✅ **Telegram** can use it too | Optional, one link |

## Install in 3 minutes

> [!IMPORTANT]
> You need: a Mac, and **your VPN subscription link** (it starts with `https://…`). It is the link you once pasted into Happ, v2rayN or Hiddify. You can usually copy it again from your VPN provider's website or Telegram bot. **If Happ, Hiddify or v2rayN with your subscription is on this Mac, you do not need to copy anything:** the installer finds the subscription there and asks whether to use it.

### Never used the Terminal? Follow these steps

1. **Copy your subscription link** (skip this step if Happ, Hiddify or v2rayN with your subscription is on this Mac). Open your VPN provider's website or bot, find "subscription link" (or "import link") and copy it. Keep it in the clipboard.
2. **Open Terminal.** Press <kbd>⌘ Cmd</kbd> + <kbd>Space</kbd>, type `Terminal`, press <kbd>Enter</kbd>.
3. **Paste this line and press Enter:**

   ```bash
   curl -fsSL https://raw.githubusercontent.com/naletchik/app-lane/main/get.sh | zsh
   ```

4. **Answer the questions.** Press <kbd>Enter</kbd> each time; the default answer is the right one.
   - If you do not have Homebrew yet, it installs it first and asks for your **Mac login password**. Nothing shows up while you type; that is normal.
   - With Happ, Hiddify or v2rayN: it shows the subscription it found there (the provider's name and site, never the link itself). Press <kbd>Enter</kbd> to use it; with several, type the number of the one you want.
   - Without them (or if you said no): when asked for the subscription, just press <kbd>Enter</kbd>: the link is taken from your clipboard.
   - "Turn the tunnel on now?" → <kbd>Enter</kbd>.
   - "Restart Claude Desktop now?" → <kbd>Enter</kbd>.
   - "Leak guard… Turn it on?" → <kbd>Enter</kbd>, then type your Mac password in the macOS window.
5. **Look at the menu bar** (top right, next to the clock). You should see a **tunnel arch with a dot**, in the same color as the other menu bar icons (<picture><source media="(prefers-color-scheme: dark)" srcset="assets/menubar/dark/green.png"><img src="assets/menubar/green.png" width="18" alt="green"></picture>). Done.

> [!TIP]
> Copied something else in the meantime and the link was rejected? Copy the link again and press <kbd>Enter</kbd> once more. To skip this step for now, type `s`.

### Prefer git?

```bash
git clone https://github.com/naletchik/app-lane.git
cd app-lane
./install.sh
```

Running the installer again updates app-lane and keeps your subscription, chosen server and on/off state.

> [!NOTE]
> The project used to be called claude-tunnel. The menu, notifications and the settings folder (`~/.config/claude-tunnel`) still use the old name; nothing needs to be reinstalled.

## Using it

Everything lives in the **menu bar icon**:

| Icon | Means | What to do |
|---|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset="assets/menubar/dark/green.png"><img src="assets/menubar/green.png" width="18" alt="green"></picture> plain, with a dot | Everything works. Inside the menu: the country and IP Claude sees, and the current server | Nothing |
| <img src="assets/menubar/yellow.png" width="18" alt="yellow"> amber | Works, with a warning: the main server is down and Claude uses the backup, or the subscription has not updated for a day; or an answer was late and the connection is being checked again | Open the menu: it says what happened. "Checking the connection" goes away by itself |
| <img src="assets/menubar/red.png" width="18" alt="red"> red | No connection, or no internet on the Mac | Press the buttons at the top of the menu, in order. No internet: nothing to press, the tunnel reconnects by itself |
| <picture><source media="(prefers-color-scheme: dark)" srcset="assets/menubar/dark/off.png"><img src="assets/menubar/off.png" width="18" alt="off"></picture> pale, no dot | The tunnel is off, Claude goes through your VPN app as before | "Turn the tunnel on" if you want it |

When something goes wrong, the top of the menu says **what happened** and **which buttons to press, in order**. You also get a notification from **Claude Tunnel** (with its own icon) if the trouble lasts about a minute, so a short hiccup does not bother you; the first time, macOS asks to allow it.

The menu has three groups. **Status**: where Claude sees you, the server (click to pick another main one), the subscription (click to update it, paste a new link, take it from your VPN app or add a second provider), the leak guard, and the apps that go through the tunnel. **Tunnel**: restart, turn off. **Help**: restart Claude Desktop, what to do if it does not work, open logs.

### Other apps and your own sites

Click the icon → **Apps through the tunnel** → **What goes through the tunnel…**. The window lists the apps from the list below that are installed on your Mac (with their icons), then the other services, and a **Sites** tab for your own sites. Turn an app on with its switch, then quit it (Cmd+Q) and open it again. Claude's switch turns the whole tunnel on or off: Claude is what the tunnel is for. Only the app's own service goes through the tunnel, the rest of your traffic is unchanged.

**Which apps need the tunnel?** An orange mark next to an app means it does not work without the tunnel and is off (point at the mark for the hint). Claude Tunnel opens the service's address on your normal connection (bypassing the VPN app too) and through the tunnel and compares the answers. The check runs only when you press **Check now**: the direct attempts come from your real IP, and your internet provider and the services can see them, so it never runs by itself.

Without the Xcode Command Line Tools the window cannot be built; then the submenu lists the whole catalog with checkmarks, as before.

| App or service | Goes through the tunnel | Why this set |
|---|---|---|
| Codex / ChatGPT (OpenAI) | `openai.com`, `chatgpt.com`, `oaistatic.com`, `oaiusercontent.com` | The Codex app (installed as ChatGPT.app), Codex CLI and ChatGPT: API, sign-in, files |
| Antigravity (Google) | `antigravity.google` and the Gemini API hosts only: `cloudcode-pa`, `daily-cloudcode-pa`, `aicode`, `businessaicode`, `generativelanguage`, `aiplatform` `.googleapis.com` | Not all of `google.com`: that would move Search, YouTube, Gmail and Maps to the tunnel too. Google sign-in stays on your normal connection |
| bb (getbb.app) | `getbb.app` | bb's own site and marketplace. Its Claude Code agents already use the tunnel; for its Codex agents also tick **Codex / ChatGPT** |
| Cursor | `cursor.sh`, `cursor.com`, `cursorapi.com` | Models, sign-in, extensions |
| Windsurf / Codeium | `windsurf.com`, `codeium.com`, `codeiumdata.com` | |
| GitHub Copilot | `githubcopilot.com`, `copilot-proxy.githubusercontent.com` | The Copilot API only; `github.com` (sign-in, git) stays on your normal connection |
| Gemini, AI Studio (Google) | `gemini.google.com`, `aistudio.google.com`, `alkalimakersuite-pa.clients6.google.com`, `generativelanguage.googleapis.com` | Again without the rest of Google |
| Perplexity | `perplexity.ai`, `pplx.ai` | |
| Grok (xAI) | `grok.com`, `x.ai`, `cursor.sh`, `cursor.com`, `cursorapi.com` | The site and Grok Build, also inside bb. Grok Build works through Cursor's servers, so their addresses are here too |
| Zed (AI) | `zed.dev` | Zed's hosted AI and sign-in |
| JetBrains IDEs and AI | `jetbrains.com`, `jetbrains.ai`, `grazie.ai` and other JetBrains domains | Sign-in, licences, plugins, JetBrains AI |
| ElevenLabs | `elevenlabs.io`, `elevenlabs.com`, `elevenlabsusercontent.com` | |
| TrainingPeaks Virtual | `indievelo.com`, `indievelo.net`, `trainingpeaks.com` | The launcher and the game; sign-in goes through TrainingPeaks |
| Docker (Docker Hub) | `docker.com`, `docker.io`, `dockerstatic.com` and Docker Hub's image storage | Pulling images, sign-in |
| YouTube | `youtube.com`, `googlevideo.com` (the video itself), `ytimg.com`, `ggpht.com`, the player's `googleapis.com` hosts and YouTube's short and embed domains | `youtube.com` alone opens the page, but the video does not play. Again without the rest of Google. Video uses a lot of your VPN subscription's traffic |
| Discord, Spotify, Notion, Figma, Slack, Zoom | each service's own domains | Lists from the community list [v2fly/domain-list-community](https://github.com/v2fly/domain-list-community) (geosite) |

**Your app is not in the list?** In the window open **Sites** (or press **Add your own site…** in the menu) and type the address of its service, for example `chat.mistral.ai` (a full link also works, it is trimmed to the site). Subdomains are included. To remove a site: the minus next to it in the window, or point at the site in the menu → **Remove from the tunnel**.

These domains go through the tunnel in your browsers too (for example chatgpt.com in Safari), and the "Claude sees you in" line still checks Claude only.

The menu speaks English or Russian, following your macOS language. To force one: `echo ru > ~/.config/claude-tunnel/lang` (or `en`).

Something broken? See **[TROUBLESHOOTING.md](TROUBLESHOOTING.md)**.

<details>
<summary><strong>Terminal commands</strong> (optional, everything is also in the menu)</summary>

```bash
~/.config/claude-tunnel/status.sh                     # where Claude sees you
~/.config/claude-tunnel/pin.sh                        # list servers
~/.config/claude-tunnel/pin.sh Germany-1 Finland-1    # pin a main and a backup server
~/.config/claude-tunnel/set-subscription.sh           # new subscription link from the clipboard
~/.config/claude-tunnel/set-subscription.sh --add     # add another provider's subscription from the clipboard
~/.config/claude-tunnel/import-vpn.sh --terminal      # take the subscription from Happ, Hiddify or v2rayN (asks which one)
~/.config/claude-tunnel/remove-subscription.sh        # list subscriptions; with a number (2, 3…) removes that one
~/.config/claude-tunnel/disable.sh                    # turn off and restore settings
~/.config/claude-tunnel/enable.sh                     # turn on
```

</details>

<details>
<summary><strong>Telegram and other apps</strong></summary>

Port `127.0.0.1:2083` (SOCKS5) sends **all** of an app's traffic through the same server. The easiest way for Telegram: open this link on your Mac and press "Connect":

```text
tg://socks?server=127.0.0.1&port=2083
```

Or by hand: Telegram → Settings → Data and Storage → Proxy → add SOCKS5 `127.0.0.1`, port `2083`. Calls will most likely not work through this proxy.

</details>

## FAQ

<details>
<summary><strong>Do I still need my VPN app?</strong></summary>

Yes, for everything except Claude. app-lane only uses the servers from your subscription; it does not replace the app. Keep your subscription paid.

</details>

<details>
<summary><strong>Which VPN providers work?</strong></summary>

Providers that work with Happ, v2rayN or Hiddify: the subscription link may return Xray configs or a list of `vless://…` / `trojan://…` links (VLESS + Reality, xhttp, WebSocket, gRPC). A Happ link like `happ://add/https://…` works too. Encrypted `happ://crypt…` links and Shadowsocks (`ss://`) servers are not supported yet.

</details>

<details>
<summary><strong>How does "Take the subscription from the VPN app" work?</strong></summary>

Happ, Hiddify and v2rayN keep the link of each subscription in their own files on your Mac. app-lane reads the link from there (it changes nothing in those apps), shows you only the provider's name, site and, where known, the number of servers, and after you confirm, checks it like a pasted link: it is saved only if it gives working servers. Only `https://` links are taken. If nothing is found (for example, the app was just installed), refresh the subscription in the VPN app and try again. The item appears in the menu only when one of these apps has its file on this Mac; with a single app, it is named in the item (**Take the subscription from Happ…**). Hiddify installed from the App Store is not supported: macOS keeps its files closed to other programs.

</details>

<details>
<summary><strong>I have VPNs from two providers. Can I use servers from both?</strong></summary>

Yes. Copy the second provider's subscription link (`https://…`), click the icon → **Subscription** → **Add another provider's subscription**. Its servers join the list with a mark in front: `P2-Germany-1`, `P2-Finland-1`. Now you can pick, for example, the main server from one provider and the backup from the other: if one provider goes down, Claude keeps working through the other.

Each subscription updates on its own. If one stops updating, its last working list stays and the others are not affected. To remove the extra one: **Subscription** → the extra subscription → **Remove this subscription**.

</details>

<details>
<summary><strong>Is my subscription link sent anywhere?</strong></summary>

No. It stays in `~/.config/claude-tunnel` on your Mac (readable only by you) and is used only to download your server list from your provider.

</details>

<details>
<summary><strong>I changed Wi-Fi and Claude stopped working</strong></summary>

Nothing to do: the tunnel notices the new network and reconnects by itself within a few seconds. If Claude still does not answer after a minute, click the icon → **Restart the tunnel**.

</details>

<details>
<summary><strong>How do I undo everything?</strong></summary>

Click the icon → **Turn the tunnel off**. Your previous proxy settings come back. To remove it completely, see [Uninstall](#uninstall).

</details>

## How it works

- **Xray**, the same engine Happ uses, runs locally. Its connections go out through your Mac's physical network card, past the VPN app's tunnel, so whether the VPN is on does not matter.
- **Servers come from your subscription** (or several, one per provider) and refresh at login and every 6 hours. A new list is used only after it passes a check; otherwise the last working one stays. Servers in regions where Claude is unavailable (RU, CN, HK, BY, IR and others) are skipped by name.
- **Pinned server.** Claude uses the main server while it is alive and a fixed backup if it dies, so your IP stays the same across restarts.
- **Reconnects by itself.** After switching on the Mac, waking it from sleep, turning Wi-Fi back on or changing networks, the tunnel comes back on its own. If Claude stops answering through it while the internet works, the tunnel restarts itself.
- **No leaks.** If the tunnel is down, Claude does not fall back to your direct connection; it gets a connection error.
- **Leak guard** (turned on during install, or in the menu: **Leak guard: off — turn on…**). While the tunnel is on, the Mac's built-in firewall refuses every direct connection to Anthropic's network. Even if something goes around the tunnel (the first seconds after login, a program that ignores the proxy), it cannot reach Claude's servers directly; Claude shows "no connection" instead. Not covered: a VPN app in a mode that hides real addresses from the Mac (fake-ip DNS) can still carry such a connection through its own server. The rule applies to every user account on this Mac. Turning the tunnel off lifts the rule, and Claude goes through your VPN app as before. It needs your Mac password once.
- **How Claude Desktop connects:** the app window uses a system PAC file that covers Claude's domains only; the Code tab uses `HTTPS_PROXY` / `HTTP_PROXY`.

Details for developers: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Limitations

- Everything except Claude and the apps you chose goes the usual way: through your VPN app when it is on, directly when it is off.
- While the leak guard is on, programs that ignore the proxy settings cannot reach Claude at all (that is the point); turn the tunnel off to let them through your VPN app.
- Encrypted `happ://crypt…` links and Shadowsocks (`ss://`) servers are not supported yet.
- Works on this Mac only. Your phone is not affected.

## Uninstall

```bash
~/.config/claude-tunnel/uninstall.sh   # turns the tunnel off, restores proxy settings, removes the services and the leak guard (asks for the Mac password)
rm -rf ~/.config/claude-tunnel         # optional: subscription, logs, settings
```

SwiftBar and Xray are removed separately: `brew uninstall --cask swiftbar`, `brew uninstall xray`.

## Security and privacy

- The subscription link and server keys are stored only in `~/.config/claude-tunnel` (mode 0600), never sent anywhere else and never committed to git.
- The link is passed to `curl` through stdin, so it does not show up in the process list.
- Local ports (2080, 2081, 2083) listen on `127.0.0.1` only.
- Subscription links must be `https://`; plain `http://` links and redirects to `http://` are refused, so nobody on your network can swap the servers.
- The settings folder and logs are readable by your Mac user only.
- The leak guard is the only part that runs as administrator: a small script and a firewall rule in `/Library/Application Support/claude-tunnel` and `/Library/LaunchDaemons`, owned by the system. It only checks whether the tunnel is on and never runs anything from your folder.
- The install command downloads the current version from this repository. You can read [get.sh](get.sh) before running it.

## Disclaimer

This is a tool for a stable network connection. You are responsible for following [Anthropic's terms of use](https://www.anthropic.com/legal/consumer-terms), your VPN provider's rules and the laws of your country. This project is not affiliated with Anthropic.

## License

[MIT](LICENSE)
