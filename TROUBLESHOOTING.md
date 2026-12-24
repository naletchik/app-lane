# What to do if Claude does not work

English | [Русский](docs/ru/TROUBLESHOOTING.md)

Start with the Claude Tunnel logo (a tunnel arch) in the menu bar, next to the clock. When something is wrong, the top of its menu says what happened and lists the buttons to press, in order.

## What the icon color means

| Icon | Means | What to do |
|---|---|---|
| Plain (same color as the other icons), with a dot | Everything works, Claude goes through the tunnel (the exit country is shown in the menu) | Nothing |
| Amber | Works with a warning: the main server is down and Claude uses the backup (your IP changed), or the subscription has not updated for a while. "Checking the connection": an answer was late | Open the menu, it shows the exact button. "Checking the connection" needs nothing, wait a minute |
| Red | No connection, Claude is offline right now. "No internet": the Mac itself is offline | Press the menu buttons from top to bottom. "No internet": check Wi-Fi, the tunnel reconnects by itself |
| Pale, no dot | The tunnel is off, Claude goes through your VPN app as before | "Turn the tunnel on" if you need it |

macOS shows a notification from **Claude Tunnel** when the trouble lasts about a minute; short hiccups and a Mac without internet do not trigger it. No notifications? System Settings → Notifications → Claude Tunnel → Allow notifications.

## Symptom → what to press

| Symptom | What to press |
|---|---|
| Claude does not answer, "no connection", red icon | 1. **Restart the tunnel**, wait 10–20 seconds. 2. Still broken: hover **Server** (the row with the server name) and pick another. 3. Still broken: **Subscription → Update now**. 4. Still broken: **Turn the tunnel off** and turn your VPN app on: Claude goes through it as before |
| Claude says "not available in your region" | Hover **Server** (the row with the server name) and pick another. Check the "Claude sees you in" line in the menu: the country must not be RU |
| Amber icon, "working through the backup" | You can leave it, Claude works. To get your stable IP back, hover **Server** (the row with the server name) and pick a live main server |
| Amber icon, "the subscription has not updated" | **Subscription → Update now**. If that fails, your provider may have changed the link: copy the new `https://…` link from the provider's website or bot and press **Subscription → New link from the clipboard** |
| Your provider subscription expired or was renewed | Copy the current `https://…` link and press **Subscription → New link from the clipboard**. With Happ, Hiddify or v2rayN: refresh the subscription there, then **Subscription → Take the subscription from…** |
| "No subscription found" | The notification says why. Usually it is enough to open your VPN app (Happ, Hiddify or v2rayN), refresh the subscription there (or turn the VPN on once) and try again. If not, copy the link and press **Subscription → New link from the clipboard** (with the tunnel off and no subscription yet: **Subscription link from the clipboard**) |
| Everything is broken, I want it back the way it was | **Turn the tunnel off**, then **Restart Claude Desktop**. Your macOS proxy settings return to what they were |
| Turned the tunnel on or off | **Restart Claude Desktop**: the window and the Code tab read proxy settings only at startup |
| macOS asks for the password when you turn the tunnel on or off, or work sites stop opening after that | This happens with some work VPNs (for example Continent): macOS resets their DNS when proxy settings change. Enter the Mac password and the DNS is put back. Pressed Cancel, or work sites still do not open: reconnect the work VPN. To avoid the question, turn the tunnel on before the work VPN |
| Changed networks (Wi-Fi ↔ cable, another hotspot) and Claude dropped | Wait a few seconds: the tunnel reconnects by itself. Still broken after a minute: **Restart the tunnel** |
| Codex, Antigravity or bb says "not available in your region" | Icon → **Apps through the tunnel** → **What goes through the tunnel…**: turn that app on, then quit it (Cmd+Q) and open it again |
| Some app (a game, a launcher, a messenger) cannot connect | Same window, after **Check now**: an orange mark next to that app → turn it on and restart the app. No mark → it works without the tunnel, so the problem is elsewhere (the app's own servers, your network) |
| A program (a script, a terminal tool) cannot reach claude.ai or api.anthropic.com while the tunnel is on | It ignores the proxy settings, so the leak guard stops it. Give it the proxy: `export HTTPS_PROXY=http://127.0.0.1:2080`, or turn the tunnel off |
| "Leak guard: not active yet" in the menu | Wait a minute; still there → press it to reinstall (asks for the Mac password) |
| A subscription link is refused | It must start with `https://`; ask your provider for the https link |
| My app is not in the list | The window's **Sites** tab (or **Add your own site…** in the menu), type its service address (for example `chat.mistral.ai`), restart the app |
| Turned on an app or added a site, nothing changed | Quit that app completely (Cmd+Q) and open it again; for a site, do the same with your browser, reloading the page may not be enough: a running program can keep using the old list. Still broken: **Restart the tunnel** |
| Antigravity cannot sign in to Google with the tunnel on | Untick **Antigravity** in **Apps through the tunnel**, restart Antigravity, sign in, then tick it again |
| No icon in the menu bar | Start SwiftBar (Applications → SwiftBar). With a crowded menu bar the icon may hide behind the notch: quit a few menu bar apps |

## If the menu did not help

The same from the Terminal:

```bash
~/.config/claude-tunnel/status.sh      # what is happening now
~/.config/claude-tunnel/disable.sh     # turn off and restore settings
~/.config/claude-tunnel/enable.sh      # turn back on
```

Reinstalling is safe and keeps your settings:

```bash
curl -fsSL https://raw.githubusercontent.com/naletchik/app-lane/main/get.sh | zsh
```

Logs are in `~/.config/claude-tunnel/logs/` (button **Open logs**):
- `update.log`: subscription updates and config changes;
- `xray.log`: tunnel connections and errors.

Check the logs before sending them to anyone: they contain IP addresses and site names.
