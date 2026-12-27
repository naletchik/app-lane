#!/usr/bin/env python3
"""Build the Xray config for the Claude-only tunnel from the providers' Happ subscriptions (Xray JSON lists).
  make-config.py --check-sub FILE   exit 0 if FILE yields >=1 usable server
  make-config.py --out FILE         build from sub.cache (+ sub-N.cache of extra providers) into FILE
  make-config.py --subs             list the subscription slots: number, servers in its cache (tab-separated)
  make-config.py --pac FILE         write the PAC file for Claude + the apps chosen in apps.txt
  make-config.py --apps             list the optional apps: id, on (1/0), English name, Russian name, first domain (tab-separated)
  make-config.py --sites            list the user's own sites from sites.txt
  make-config.py --catalog          the app catalog as JSON: on/off, installed path, last check; plus the own sites
  make-config.py --probe [all|ID..] check whether apps work without the tunnel (default: installed and chosen);
                                    writes probe.json, prints id, verdict, installed, on, en, ru, direct, tunnel
  make-config.py --listed DOMAIN    exit 0 if DOMAIN is in the tunnel list exactly
  make-config.py --covered DOMAIN   exit 0 if DOMAIN already goes through the tunnel
  make-config.py --norm-site TEXT   print TEXT as a clean domain (from a URL or host), exit 1 if it is not one
  make-config.py --vpn-apps         VPN apps on this Mac we can take a subscription from (Happ, Hiddify, v2rayN)
  make-config.py --vpn-subs         list their subscriptions, newest first: id, host, servers, last refresh
                                    (dd.mm hh:mm), name, 1 if it is the main subscription now, app
                                    (tab-separated; no links)
  make-config.py --vpn-why          why that list is empty: none, links (no plain https link) or format
  make-config.py --vpn-url ID FILE  write the link of subscription ID from that list to FILE, exit 1 if none
The physical interface is a placeholder (__IFACE__), filled in by run.sh at start. Secrets are never printed."""
import base64, copy, datetime, hashlib, json, pathlib, re, sys, urllib.parse, uuid

DIR = pathlib.Path.home() / ".config/claude-tunnel"
CLAUDE = ["claude.ai", "claude.com", "anthropic.com", "claudeusercontent.com", "claude.site"]
# Optional apps and services that can also go through the tunnel (window "What goes through the tunnel",
# menu bar). The choice is one id per line in apps.txt. Per entry:
#   en, ru   name in the interface
#   domains  whole domains (with subdomains) or exact hosts, kept as narrow as the app allows: everything listed
#            here also leaves via the tunnel in browsers
#   bundles  macOS bundle ids that mean "this app is installed" (a trailing "." matches a prefix); none = a web service
#   probe    a URL fetched directly and through the tunnel to tell whether the service works without the tunnel
# Domains of services outside AI come from v2fly/domain-list-community (geosite) where it has them.
APPS = {
    # Codex desktop app (ChatGPT.app), Codex CLI, ChatGPT: API, sign-in, web assets
    "openai": {"en": "ChatGPT / Codex (OpenAI)", "ru": "ChatGPT / Codex (OpenAI)",
               "domains": ["openai.com", "chatgpt.com", "oaistatic.com", "oaiusercontent.com"],
               "bundles": ["com.openai.chat", "com.openai.codex"], "probe": "https://api.openai.com/v1/models"},
    # Antigravity: only its own site and the Gemini/Cloud Code API hosts, not google.com or googleapis.com
    # as a whole (that would move Search, YouTube, Gmail, Maps etc. to the tunnel). Google sign-in stays direct.
    "google": {"en": "Antigravity (Google)", "ru": "Antigravity (Google)",
               "domains": ["antigravity.google", "cloudcode-pa.googleapis.com", "daily-cloudcode-pa.googleapis.com",
                           "aicode.googleapis.com", "businessaicode.googleapis.com",
                           "generativelanguage.googleapis.com", "aiplatform.googleapis.com"],
               "bundles": ["com.google.antigravity"],
               "probe": "https://generativelanguage.googleapis.com/v1beta/models"},
    # bb (getbb.app): its own site/marketplace; its Claude Code agents already use the Claude domains,
    # its Codex agents need the "openai" entry
    "bb": {"en": "bb (getbb.app)", "ru": "bb (getbb.app)", "domains": ["getbb.app"],
           "bundles": ["dev.bb.desktop"], "probe": "https://getbb.app/"},
    "cursor": {"en": "Cursor", "ru": "Cursor", "domains": ["cursor.sh", "cursor.com", "cursorapi.com"],
               "bundles": ["com.todesktop.230313mzl4w4u92"], "probe": "https://api2.cursor.sh/"},
    "windsurf": {"en": "Windsurf / Codeium", "ru": "Windsurf / Codeium",
                 "domains": ["windsurf.com", "codeium.com", "codeiumdata.com"],
                 "bundles": ["com.exafunction.windsurf"], "probe": "https://windsurf.com/"},
    # Copilot API only: github.com itself (sign-in, git) stays direct. Shown as installed with VS Code.
    "copilot": {"en": "GitHub Copilot", "ru": "GitHub Copilot",
                "domains": ["githubcopilot.com", "copilot-proxy.githubusercontent.com"],
                "bundles": ["com.microsoft.VSCode"], "probe": "https://api.githubcopilot.com/"},
    # Gemini web/app and AI Studio, again without the rest of Google
    "gemini": {"en": "Gemini, AI Studio (Google)", "ru": "Gemini, AI Studio (Google)",
               "domains": ["gemini.google.com", "aistudio.google.com", "alkalimakersuite-pa.clients6.google.com",
                           "generativelanguage.googleapis.com"],
               "bundles": [], "probe": "https://gemini.google.com/"},
    "perplexity": {"en": "Perplexity", "ru": "Perplexity", "domains": ["perplexity.ai", "pplx.ai"],
                   "bundles": ["ai.perplexity.mac"], "probe": "https://www.perplexity.ai/"},
    # The Grok Build CLI (also bb's Grok agents) signs in and gets its models through Cursor's servers
    "grok": {"en": "Grok (xAI)", "ru": "Grok (xAI)",
             "domains": ["grok.com", "x.ai", "cursor.sh", "cursor.com", "cursorapi.com"],
             "bundles": [], "probe": "https://grok.com/"},
    "zed": {"en": "Zed (AI)", "ru": "Zed (ИИ)", "domains": ["zed.dev"],
            "bundles": ["dev.zed.Zed"], "probe": "https://zed.dev/"},
    # JetBrains IDEs and JetBrains AI (geosite jetbrains + jetbrains-ai)
    "jetbrains": {"en": "JetBrains IDEs and AI", "ru": "JetBrains IDE и ИИ",
                  "domains": ["jetbrains.com", "jetbrains.ai", "jetbrains.cloud", "jetbrains.dev", "jetbrains.net",
                              "jetbrains.space", "jb.gg", "intellij.net", "grazie.ai", "grazie.aws.intellij.net",
                              "myjetbrains.com", "kotlinlang.org"],
                  "bundles": ["com.jetbrains.", "com.google.android.studio"],
                  "probe": "https://account.jetbrains.com/"},
    "elevenlabs": {"en": "ElevenLabs", "ru": "ElevenLabs",
                   "domains": ["elevenlabs.io", "elevenlabs.com", "elevenlabsusercontent.com"],
                   "bundles": [], "probe": "https://api.elevenlabs.io/v1/models"},
    # TrainingPeaks Virtual (ex indieVelo): launcher and game; sign-in goes through TrainingPeaks
    "tpv": {"en": "TrainingPeaks Virtual", "ru": "TrainingPeaks Virtual",
            "domains": ["indievelo.com", "indievelo.net", "trainingpeaks.com"],
            "bundles": ["com.indieVelo.launcher", "com.indievelo.client"], "probe": "https://api.indievelo.com/"},
    "docker": {"en": "Docker (Docker Hub)", "ru": "Docker (Docker Hub)",
               "domains": ["docker.com", "docker.io", "dockerstatic.com",
                           "docker-images-prod.6aa30f8b08e16409b46e0173d6de2f56.r2.cloudflarestorage.com"],
               "bundles": ["com.docker.docker"], "probe": "https://registry-1.docker.io/v2/"},
    "discord": {"en": "Discord", "ru": "Discord",
                "domains": ["discord.com", "discord.gg", "discord.media", "discord.co", "discord.dev", "discord.new",
                            "discord.gift", "discord.gifts", "discord.store", "discord.tools", "dis.gd",
                            "discordapp.com", "discordapp.net", "discordcdn.com", "discordstatus.com",
                            "discordsays.com", "discord-activities.com", "discordactivities.com",
                            "discord-attachments-uploads-prd.storage.googleapis.com"],
                "bundles": ["com.hnc.Discord"], "probe": "https://discord.com/api/v9/gateway"},
    "spotify": {"en": "Spotify", "ru": "Spotify",
                "domains": ["spotify.com", "scdn.co", "spotifycdn.com", "spotifycdn.net", "pscdn.co", "spoti.fi",
                            "spotify.link", "audio-ak-spotify-com.akamaized.net",
                            "audio4-ak-spotify-com.akamaized.net", "heads-ak-spotify-com.akamaized.net",
                            "heads4-ak-spotify-com.akamaized.net", "spotify.map.fastly.net",
                            "spotify.map.fastlylb.net"],
                "bundles": ["com.spotify.client"], "probe": "https://open.spotify.com/"},
    # YouTube: the video itself comes from googlevideo.com, the player API from two googleapis.com hosts, so
    # youtube.com alone opens the page but plays nothing. The rest of Google stays direct; the country domains
    # of the geosite list are left out (they only redirect to youtube.com).
    "youtube": {"en": "YouTube", "ru": "YouTube",
                "domains": ["youtube.com", "googlevideo.com", "ytimg.com", "ggpht.com", "yt3.googleusercontent.com",
                            "youtubei.googleapis.com", "youtube.googleapis.com",
                            "youtubeembeddedplayer.googleapis.com", "youtu.be", "yt.be", "youtube-nocookie.com",
                            "youtubekids.com"],
                "bundles": [], "probe": "https://www.youtube.com/generate_204"},
    "notion": {"en": "Notion", "ru": "Notion",
               "domains": ["notion.so", "notion.com", "notion.site", "notion-static.com", "notionusercontent.com"],
               "bundles": ["notion.id"], "probe": "https://www.notion.so/api/v3/getPublicPageData"},
    "figma": {"en": "Figma", "ru": "Figma", "domains": ["figma.com"],
              "bundles": ["com.figma.Desktop"], "probe": "https://www.figma.com/"},
    "slack": {"en": "Slack", "ru": "Slack",
              "domains": ["slack.com", "slack-edge.com", "slack-files.com", "slack-imgs.com", "slack-msgs.com",
                          "slack-redir.net", "slackb.com"],
              "bundles": ["com.tinyspeck.slackmacgap"], "probe": "https://slack.com/api/api.test"},
    "zoom": {"en": "Zoom", "ru": "Zoom", "domains": ["zoom.us", "zoom.com"],
             "bundles": ["us.zoom.xos"], "probe": "https://zoom.us/"},
}
# The user's own sites: one domain per line in sites.txt (menu: "Add your own site..."), subdomains included.
SITE_RE = re.compile(r"^(?=.{4,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]$")
FLAGS = ["🇷🇺", "🇨🇳", "🇭🇰", "🇮🇷", "🇰🇵", "🇧🇾", "🇸🇾", "🇨🇺", "🇲🇴"]
WORDS = ["ru", "rus", "russia", "russian", "россия", "рф", "москва", "moscow", "china", "hongkong",
         "hong kong", "belarus", "беларусь", "iran"]
PRIVATE = ["127.0.0.0/8", "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "169.254.0.0/16"]


def blocked(name):
    n = name.lower()
    return any(f in name for f in FLAGS) or any(
        re.search(r"(?<![a-zа-яё])" + re.escape(w) + r"(?![a-zа-яё])", n) for w in WORDS) or "россий" in n


def link_name(name):
    """'🇩🇪1️⃣-x' -> 'DE1-x': flags become country codes and keycaps plain digits, so names from links stay
    readable after the tag cleanup in build(). Only for link subscriptions (JSON ones keep their names and pins)."""
    name = re.sub("[\U0001F1E6-\U0001F1FF]{2}", lambda m: "".join(chr(ord(c) - 0x1F1E6 + 65) for c in m.group()), name)
    return name.replace("\uFE0F", "").replace("\u20E3", "")


FINGERPRINTS = {"chrome", "firefox", "safari", "ios", "android", "edge", "360", "qq", "random", "randomized",
                "randomizednoalpn"}


def link_outbound(link):
    """One vless:// or trojan:// share link -> (name, Xray outbound), or None if it is not supported."""
    p = urllib.parse.urlsplit(link.strip())
    if p.scheme not in ("vless", "trojan") or not p.hostname or not p.username:
        return None
    q = {k: v[0] for k, v in urllib.parse.parse_qs(p.query).items()}
    try:
        port = p.port
    except ValueError:
        return None
    if not port:
        return None
    user = urllib.parse.unquote(p.username)
    if q.get("allowInsecure") in ("1", "true"):
        return None  # removed in Xray 26; never turn certificate checks off silently
    fp = q.get("fp") if q.get("fp") in FINGERPRINTS else ""  # unknown value would break the whole config
    if p.scheme == "vless":
        try:
            uuid.UUID(user)
        except ValueError:
            return None
        u = {"id": user, "encryption": q.get("encryption") or "none"}
        if q.get("flow"):
            u["flow"] = q["flow"]
        o = {"protocol": "vless", "settings": {"vnext": [{"address": p.hostname, "port": port, "users": [u]}]}}
    else:
        o = {"protocol": "trojan", "settings": {"servers": [{"address": p.hostname, "port": port, "password": user}]}}
    net = q.get("type") or "tcp"
    net = {"raw": "tcp", "splithttp": "xhttp"}.get(net, net)
    host, path = q.get("host", ""), q.get("path", "")
    st = {"network": net}
    if net == "ws":
        st["wsSettings"] = {"path": path or "/", **({"host": host} if host else {})}
    elif net == "httpupgrade":
        st["httpupgradeSettings"] = {"path": path or "/", **({"host": host} if host else {})}
    elif net == "xhttp":
        if (q.get("mode") or "auto") not in ("auto", "packet-up", "stream-up", "stream-one"):
            return None
        x = {"path": path or "/", "mode": q.get("mode") or "auto", **({"host": host} if host else {})}
        extra = {}
        if q.get("extra"):
            try:
                extra = json.loads(q["extra"])
            except ValueError:
                return None
            if not isinstance(extra, dict):
                return None
        if q.get("x_padding_bytes"):
            extra.setdefault("xPaddingBytes", q["x_padding_bytes"])
        if extra:
            x["extra"] = extra
        st["xhttpSettings"] = x
    elif net == "grpc":
        st["grpcSettings"] = {"serviceName": q.get("serviceName", ""), "multiMode": q.get("mode") == "multi",
                              **({"authority": q["authority"]} if q.get("authority") else {})}
    elif net != "tcp" or q.get("headerType", "none") != "none":
        return None  # kcp, quic, tcp with header obfuscation: not supported
    sec = q.get("security") or ("tls" if p.scheme == "trojan" else "none")
    sni = q.get("sni") or q.get("peer") or host or p.hostname
    if sec == "tls":
        t = {"serverName": sni}
        if fp:
            t["fingerprint"] = fp
        if q.get("alpn"):
            t["alpn"] = [a for a in q["alpn"].split(",") if a]
        st["security"], st["tlsSettings"] = "tls", t
    elif sec == "reality":
        try:
            if len(base64.urlsafe_b64decode(q.get("pbk", "") + "=" * (-len(q.get("pbk", "")) % 4))) != 32:
                return None
        except ValueError:
            return None
        st["security"] = "reality"
        st["realitySettings"] = {"serverName": sni, "fingerprint": fp or "chrome", "publicKey": q["pbk"],
                                 "shortId": q.get("sid", ""), **({"spiderX": q["spx"]} if q.get("spx") else {})}
    else:
        return None  # no tls/reality: Xray refuses vless and trojan without encryption to a public host
    o["streamSettings"] = st
    return urllib.parse.unquote(p.fragment) or p.hostname, o


def links(body):
    """A subscription of share links: plain lines or base64 of them -> [profile-like dicts] for servers()."""
    text = body.strip()
    if "://" not in text:
        try:
            text = base64.b64decode(re.sub(r"\s+", "", text).replace("-", "+").replace("_", "/") + "===").decode()
        except (ValueError, UnicodeDecodeError):
            return []
    out = []
    for line in text.splitlines():
        r = link_outbound(line) if "://" in line else None
        if r:
            out.append({"remarks": r[0], "outbounds": [r[1]], "_link": True})
    return out


def servers(body):
    """Return [(name, outbound)] for single-server, non-blocked profiles.
    The subscription is either Xray JSON (a list of profiles) or share links (vless://, trojan://, base64 or not)."""
    try:
        data = json.loads(body)
    except ValueError:
        data = links(body)
    out, seen = [], set()
    for prof in data if isinstance(data, list) else [data]:
        if not isinstance(prof, dict):
            continue
        name = str(prof.get("remarks") or "server")
        proxies = [o for o in prof.get("outbounds", []) if isinstance(o, dict)
                   and o.get("protocol") in ("vless", "vmess", "trojan", "shadowsocks") and not o.get("proxySettings")]
        if len(proxies) != 1 or blocked(name):  # skip AUTO/balancer profiles and unsupported regions
            continue
        if prof.get("_link"):
            name = link_name(name)
        o = copy.deepcopy(proxies[0])
        # links: one server often comes as several links that differ only in transport (xhttp, ws): keep each
        key = json.dumps([o.get("settings"), o.get("streamSettings") if prof.get("_link") else None], sort_keys=True)
        if key in seen:
            continue
        seen.add(key)
        out.append((name, o))
    return out


def slots():
    """[(slot, name prefix, cache file)]: slot 1 is the main subscription (sub.cache, names as the provider
    gives them), slots N >= 2 are extra providers (sub-N.cache, names prefixed "PN-" so they never clash)."""
    out = [(1, "", DIR / "sub.cache")]
    for f in DIR.glob("sub-*.cache"):
        n = f.name[4:-6]
        # only slots that still have their link (remove-subscription.sh deletes both files)
        if n.isdigit() and int(n) >= 2 and str(int(n)) == n and (DIR / f"sub-{n}.url").exists():
            out.append((int(n), f"P{n}-", f))
    return sorted(out)


def all_servers():
    """Servers of every slot, in slot order. A missing or unreadable cache only drops that slot."""
    out = []
    for n, prefix, f in slots():
        try:
            body = f.read_text(errors="replace")
        except OSError:
            continue
        out += [(prefix, name, o) for name, o in sorted(servers(body), key=lambda s: s[0])]
    return out


def chosen_apps():
    f = DIR / "apps.txt"
    ids = [l.strip() for l in f.read_text().splitlines()] if f.exists() else []
    return [a for a in APPS if a in ids]


def norm_site(text):
    """'https://www.Example.com/path' -> 'example.com'; None if it is not a domain name."""
    h = text.strip().lower()
    h = re.sub(r"^[a-z][a-z0-9+.-]*://", "", h).split("/")[0].split("?")[0].split("#")[0]
    h = h.rsplit("@", 1)[-1].split(":")[0].strip(".")
    if h.startswith("www."):
        h = h[4:]
    return h if SITE_RE.match(h) else None


def own_sites():
    f = DIR / "sites.txt"
    out = []
    for l in (f.read_text().splitlines() if f.exists() else []):
        d = norm_site(l)
        if d and d not in out:
            out.append(d)
    return out


def tunnel_domains():
    out = []
    for d in CLAUDE + [d for a in chosen_apps() for d in APPS[a]["domains"]] + own_sites():
        if d not in out:
            out.append(d)
    return out


def pac():
    doms = json.dumps(tunnel_domains())
    return ("function FindProxyForURL(url, host) {\n"
            f"  var d = {doms};\n"
            "  for (var i = 0; i < d.length; i++) {\n"
            '    if (host == d[i] || dnsDomainIs(host, "." + d[i])) return "PROXY 127.0.0.1:2080";\n'
            "  }\n"
            '  return "DIRECT";\n'
            "}\n")


def write_atomic(path, text, mode=0o600):
    import os
    tmp = path.with_name(path.name + f".tmp.{os.getpid()}")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, mode)
    with os.fdopen(fd, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def build(srv):
    if not srv:
        sys.exit("ERROR: no usable servers in subscription")
    outs, tags = [], []
    for prefix, name, o in srv:
        tag = "s-" + prefix + re.sub(r"[^\w-]+", "_", name, flags=re.UNICODE).strip("_")[:40]
        while tag + "." in tags:
            tag += "_"
        tag += "."  # terminator: Xray selectors match by prefix, so "s-Finland-1" must not match "s-Finland-10"
        o["tag"] = tag
        so = o.setdefault("streamSettings", {}).setdefault("sockopt", {})
        so["interface"] = "__IFACE__"      # bypass Happ's TUN: dial over the physical interface
        so["domainStrategy"] = "UseIPv4"   # resolve server names with Xray's own DNS, not Happ fake-ip
        outs.append(o)
        tags.append(tag)
    # pinned.txt: line 1 = primary server, line 2 = backup (names as printed in update.log).
    # Claude always uses the primary while it is alive and the fixed backup otherwise, so the exit IP
    # survives restarts. Without pinned.txt (or if the names vanished) the fastest server is picked.
    pin_file = DIR / "pinned.txt"
    names = [t[2:-1] for t in tags]
    pins = [l.strip() for l in pin_file.read_text().splitlines() if l.strip()] if pin_file.exists() else []
    pins = [p for p in pins if p in names]
    selector, fallback = ["s-"], tags[0]
    observed = ["s-"]
    if pins:
        selector = ["s-" + pins[0] + "."]
        backup = pins[1] if len(pins) > 1 else next(n for n in names + pins if n != pins[0])
        fallback = "s-" + backup + "."
        observed = [selector[0], fallback]   # the other servers are never used while a pin is set: no need to probe them
    # Everything that is not Claude or a chosen app follows the Mac's normal routing (the VPN app's TUN when it
    # is on): HTTPS_PROXY points every GUI program at Xray, so binding "direct" to the physical card would move
    # all their traffic off the VPN to the real IP. Only Xray's own DNS (server names) and the servers use the card.
    direct = {"tag": "direct", "protocol": "freedom"}
    direct_nic = {"tag": "direct-nic", "protocol": "freedom",
                  "streamSettings": {"sockopt": {"interface": "__IFACE__"}}}
    cfg = {
        "log": {"loglevel": "warning"},
        "dns": {"servers": ["8.8.8.8", "1.1.1.1"], "tag": "dns-internal"},
        "inbounds": [
            {"tag": "in", "listen": "127.0.0.1", "port": 2080, "protocol": "http"},
            {"tag": "in-all", "listen": "127.0.0.1", "port": 2083, "protocol": "socks", "settings": {"udp": False}},
        ],
        "outbounds": [direct, direct_nic, *outs],
        # judged on several recent probes, so one timed-out probe does not move Claude to the backup
        "burstObservatory": {"subjectSelector": observed,
                             "pingConfig": {"destination": "https://claude.ai/cdn-cgi/trace", "interval": "30s",
                                            "sampling": 4, "timeout": "8s"}},
        "routing": {
            "domainStrategy": "AsIs",
            "balancers": [{"tag": "claude", "selector": selector, "strategy": {"type": "leastPing"},
                           "fallbackTag": fallback}],
            "rules": [
                {"inboundTag": ["dns-internal"], "outboundTag": "direct-nic"},
                {"ip": PRIVATE, "outboundTag": "direct"},
                {"inboundTag": ["in-all"], "balancerTag": "claude"},
                {"domain": ["domain:" + d for d in tunnel_domains()], "balancerTag": "claude"},
                {"network": "tcp,udp", "outboundTag": "direct"},
            ],
        },
    }
    label = [n + (" [primary]" if pins and n == pins[0] else
                  " [backup]" if len(pins) > 1 and n == pins[1] else "") for n in names]
    return cfg, label


# Subscriptions of other VPN apps on this Mac, so the user does not have to copy the link by hand.
# Happ logs every subscription refresh, link included, in subscription_log.txt:
#   [14.12.2026 22:53:58] Subscription #-1799551133 starting update from: https://…
#   [14.12.2026 22:53:58] [UPDATE][INFO] <name> fetching subscription from <host>
#   [14.12.2026 22:53:58] Subscription #-1799551133 updated successfully: 3 servers imported/updated
# Hiddify (table profile_entries) and v2rayN (table SubItem) keep them in SQLite databases.
LIB = pathlib.Path.home() / "Library"
HAPP_LOG = LIB / "Application Support/Happ/logs/subscription_log.txt"
HIDDIFY_DB = LIB / "db.sqlite"   # yes, right in ~/Library; the name is generic, so see vpn_apps()
V2RAYN_DB = LIB / "Application Support/v2rayN/guiConfigs/guiNDB.db"
HAPP_START = re.compile(r"^\[(\d\d)\.(\d\d)\.(\d{4}) (\d\d:\d\d):\d\d\] Subscription #(-?\d+) starting update from: (\S+)\s*$")
HAPP_NAME = re.compile(r"\[UPDATE\]\[INFO\]\s*(.*?)\s+fetching subscription from (\S+)\s*$")
HAPP_DONE = re.compile(r"Subscription #(-?\d+) updated successfully: (\d+) servers")


class UnknownFormat(Exception):
    """The app's file is there, but not in the form we know (e.g. a newer version of the app)."""


def link_host(url):
    """The host of a link we accept (plain https://, clean host, no quotes or spaces), else ""."""
    try:
        u = urllib.parse.urlsplit(url)
        host = (u.hostname or "").lower()
    except ValueError:
        return ""
    ok = u.scheme == "https" and re.fullmatch(r"[a-z0-9.-]+", host) and not re.search(r"[\s\"\\'`]", url)
    return host if ok else ""


def happ_links():
    """Happ: the latest link of each subscription in the log, as (url, name, servers, time)."""
    text = HAPP_LOG.read_text(errors="replace")
    subs, last = {}, None   # Happ id -> [url, name, servers, time]
    for line in text.splitlines():
        m = HAPP_START.match(line)
        if m:
            day, month, year, hm, sid, url = m.groups()
            last = None
            try:
                at = datetime.datetime.strptime(f"{year}{month}{day} {hm}", "%Y%m%d %H:%M")
            except ValueError:
                continue
            old = subs.get(sid, ["", "", None, None])
            subs[sid] = [url, old[1], old[2], at] if old[0] == url else [url, "", None, at]
            last = sid
            continue
        m = HAPP_NAME.search(line)
        if m and last and m.group(2).lower() == link_host(subs[last][0]):
            subs[last][1], last = m.group(1), None
            continue
        m = HAPP_DONE.search(line)
        if m and m.group(1) in subs:
            subs[m.group(1)][2] = int(m.group(2))
    if not subs and re.search(r"https?://|happ://|Subscription #", text):
        raise UnknownFormat
    return list(subs.values())


def read_db(path, *queries):
    """Rows (as dicts) of each query. Works on a private copy: the app may be running, and opening its own
    database could leave files next to it. The copy holds links, so it is deleted right away."""
    import shutil, sqlite3, tempfile
    for attempt in (1, 2):   # the app may write during the copy: try once more
        with tempfile.TemporaryDirectory() as tmp:   # 0700
            try:
                for ext in ("", "-wal", "-journal"):
                    src = pathlib.Path(str(path) + ext)
                    if src.exists():
                        shutil.copyfile(src, f"{tmp}/copy.db{ext}")
                db = sqlite3.connect(f"{tmp}/copy.db")
                try:
                    db.row_factory = sqlite3.Row
                    db.text_factory = lambda b: b.decode(errors="replace")
                    return [[dict(r) for r in db.execute(q)] for q in queries]
                finally:
                    db.close()
            except (sqlite3.Error, OSError):   # OSError: the app closed and removed its -wal just now
                if attempt == 2:
                    raise UnknownFormat


def app_time(v):
    """A time from an app's database (unix seconds or ISO 8601 text) as local time, None if never or unknown."""
    try:
        if isinstance(v, int):
            return datetime.datetime.fromtimestamp(v) if v > 0 else None
        m = re.match(r"(\d{4}-\d\d-\d\d)[T ](\d\d:\d\d)[\d:.]*\s*(Z|[+-]\d\d:?\d\d)?$", v or "")
        at = datetime.datetime.strptime(f"{m.group(1)} {m.group(2)}", "%Y-%m-%d %H:%M")
        if not m.group(3):
            return at
        zone = datetime.datetime.strptime(m.group(3).replace("Z", "+0000"), "%z").tzinfo
        return at.replace(tzinfo=zone).astimezone().replace(tzinfo=None)
    except (AttributeError, TypeError, ValueError, OverflowError, OSError):
        return None


def hiddify_links():
    rows, = read_db(HIDDIFY_DB, "SELECT * FROM profile_entries")
    if rows and "url" not in rows[0]:
        raise UnknownFormat
    return [(r["url"], r.get("name"), None, app_time(r.get("last_update"))) for r in rows if r["url"]]


def v2rayn_links():
    rows, counts = read_db(V2RAYN_DB, "SELECT * FROM SubItem",
                           "SELECT Subid, count(*) AS n FROM ProfileItem GROUP BY Subid")
    if rows and "Url" not in rows[0]:
        raise UnknownFormat
    n = {r["Subid"]: r["n"] for r in counts}
    return [(r["Url"], r.get("Remarks"), n.get(r.get("Id")), app_time(r.get("UpdateTime"))) for r in rows if r["Url"]]


def vpn_apps():
    """{app name: its reader} for the VPN apps whose subscription file is on this Mac. Opens nothing: the menu
    asks every 30 s."""
    # ~/Library/db.sqlite could belong to anything: count it only next to other traces of Hiddify
    hiddify = [LIB / "Application Support/apple.hiddify.com", LIB / "Application Support/app.hiddify.com",
               pathlib.Path("/Applications/Hiddify.app"), pathlib.Path.home() / "Applications/Hiddify.app"]
    return {name: read for name, read, there in (
        ("Happ", happ_links, HAPP_LOG.is_file()),
        ("Hiddify", hiddify_links, HIDDIFY_DB.is_file() and any(p.exists() for p in hiddify)),
        ("v2rayN", v2rayn_links, V2RAYN_DB.is_file())) if there}


def vpn_subs():
    """(subscriptions, why): the VPN apps' subscriptions, one dict per distinct https link (id, url, app, host,
    name, servers, at, current), most recently refreshed first. If there are none, why says the reason: "links"
    (only links we do not take: http://, encrypted…), "format" (a file we cannot read) or "none"."""
    best, why = {}, "none"
    for app, read in vpn_apps().items():
        try:
            links = read()
        except (UnknownFormat, OSError):
            why = "format" if why == "none" else why
            continue
        for url, name, servers, at in links:
            url = str(url).strip()
            host = link_host(url)
            if not host:
                why = "links"
                continue
            # a name from the provider: shown in a dialog, so printable text only, no quotes or backslashes
            name = "".join(c for c in str(name or "") if c.isprintable() and c not in "\"\\").strip()[:40]
            s = {"id": hashlib.sha256(url.encode()).hexdigest()[:16], "url": url, "app": app, "host": host,
                 "name": name, "servers": servers, "at": at or datetime.datetime(1970, 1, 1)}
            if url not in best or s["at"] > best[url]["at"]:   # the same link twice: the one refreshed last
                best[url] = s
    try:
        cur = (DIR / "subscription.url").read_text().strip()
    except OSError:
        cur = ""
    out = list(best.values())
    # an app refreshes its subscriptions all at once, so the order within one round means nothing: those of the
    # latest round first, the one with more servers on top; then the rest (perhaps no longer used), newest first
    if out:
        edge = max(s["at"] for s in out) - datetime.timedelta(minutes=5)
        out.sort(key=lambda s: (s["at"] >= edge, s["servers"] or 0 if s["at"] >= edge else 0, s["at"]), reverse=True)
    for s in out:
        s["current"] = s["url"] == cur
    return out, why


def installed_apps():
    """{app id: path of the installed .app} for catalog entries found in the usual application folders."""
    import plistlib
    found = {}
    roots = [pathlib.Path("/Applications"), pathlib.Path("/Applications/Utilities"),
             pathlib.Path.home() / "Applications", pathlib.Path.home() / "Applications/JetBrains Toolbox"]
    for root in roots:
        try:
            apps = sorted(p for p in root.iterdir() if p.suffix == ".app")
        except OSError:
            continue
        for p in apps:
            try:
                bid = plistlib.loads((p / "Contents/Info.plist").read_bytes()).get("CFBundleIdentifier", "")
            except Exception:
                continue
            for k, x in APPS.items():
                if k not in found and any(bid == b or (b.endswith(".") and bid.startswith(b)) for b in x["bundles"]):
                    found[k] = str(p)
    return found


# --- probe: does a service work without the tunnel? -------------------------------------------------
# Direct = over the physical interface (IP_BOUND_IF), name resolved by asking 8.8.8.8 over that interface,
# so neither the VPN app's TUN nor its fake-ip DNS is involved. Tunnel = Xray's SOCKS inbound (2083), which
# sends everything through the server. Only the HTTP status is kept: no bodies, no headers.
IP_BOUND_IF = 25  # <netinet/in.h> on macOS


def bound_socket(iface, kind):
    import socket
    s = socket.socket(socket.AF_INET, kind)
    s.setsockopt(socket.IPPROTO_IP, IP_BOUND_IF, socket.if_nametoindex(iface))
    return s


def resolve_direct(host, iface, timeout=4):
    """IPv4 addresses of host from 8.8.8.8 / 1.1.1.1, asked over iface. Raises OSError if none."""
    import random, socket, struct
    qid = random.randrange(65536)
    q = struct.pack(">HHHHHH", qid, 0x0100, 1, 0, 0, 0)
    q += b"".join(bytes([len(p)]) + p.encode("idna") for p in host.split(".")) + b"\0" + struct.pack(">HH", 1, 1)

    def skip_name(b, i):
        while True:
            n = b[i]
            if n == 0:
                return i + 1
            if n & 0xC0 == 0xC0:
                return i + 2
            i += n + 1

    for server in ("8.8.8.8", "1.1.1.1"):
        s = bound_socket(iface, socket.SOCK_DGRAM)
        s.settimeout(timeout)
        try:
            s.sendto(q, (server, 53))
            b = s.recv(2048)
        except OSError:
            continue
        finally:
            s.close()
        rid, flags, qd, an = struct.unpack(">HHHH", b[:8])
        if rid != qid or flags & 0x000F:
            continue
        i = 12
        for _ in range(qd):
            i = skip_name(b, i) + 4
        ips = []
        for _ in range(an):
            i = skip_name(b, i)
            typ, cls, _ttl, ln = struct.unpack(">HHIH", b[i:i + 10])
            i += 10
            if typ == 1 and cls == 1 and ln == 4:
                ips.append(socket.inet_ntoa(b[i:i + 4]))
            i += ln
        if ips:
            return ips
    raise OSError("dns")


def socks_connect(host, port, timeout):
    import socket, struct
    s = socket.create_connection(("127.0.0.1", 2083), timeout=timeout)
    s.sendall(b"\x05\x01\x00")
    if s.recv(2) != b"\x05\x00":
        raise OSError("socks")
    h = host.encode("idna")
    s.sendall(b"\x05\x01\x00\x03" + bytes([len(h)]) + h + struct.pack(">H", port))
    head = s.recv(4)
    if len(head) < 4 or head[1] != 0:
        raise OSError("socks")
    rest = {1: 6, 4: 18}.get(head[3])
    if rest is None:
        rest = s.recv(1)[0] + 2
    while rest > 0:
        chunk = s.recv(rest)
        if not chunk:
            raise OSError("socks")
        rest -= len(chunk)
    return s


def fetch_status(url, via, iface, timeout=8):
    """HTTP status of a GET to url (redirects not followed), or a short failure word."""
    import http.client, socket, ssl
    u = urllib.parse.urlsplit(url)
    host, path = u.hostname, (u.path or "/") + ("?" + u.query if u.query else "")

    class Conn(http.client.HTTPSConnection):
        def connect(self):
            if via == "tunnel":
                raw = socks_connect(host, 443, timeout)
            else:
                raw = bound_socket(iface, socket.SOCK_STREAM)
                raw.settimeout(timeout)
                raw.connect((resolve_direct(host, iface)[0], 443))
            self.sock = ssl.create_default_context().wrap_socket(raw, server_hostname=host)

    c = Conn(host, 443, timeout=timeout)
    try:
        c.request("GET", path, headers={"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
                                        "Accept": "*/*", "Connection": "close"})
        return c.getresponse().status
    except ssl.SSLError:
        return "tls"
    except socket.timeout:
        return "timeout"
    except OSError as e:
        return "dns" if str(e) == "dns" else "socks" if str(e) == "socks" else "error"
    finally:
        c.close()


def verdict(direct, tunnel, direct_path_ok=True):
    """blocked = needs the tunnel, ok = works without it, unknown = cannot tell.
    Only "blocked" leads to a hint and a notification, so it is given only on clear evidence."""
    if isinstance(tunnel, str):
        return "unknown"  # the tunnel is down too
    if isinstance(direct, str):
        # a failure on the direct side means a block only if the direct path itself works (control check)
        return "blocked" if direct_path_ok else "unknown"
    if direct == tunnel:
        return "unknown" if direct in (403, 451) else "ok"  # the same refusal on both sides proves nothing
    if direct in (403, 451):
        return "blocked"  # a country block: OpenAI 403 vs 401, Grok 403 vs 200
    if 300 <= direct < 400 and 200 <= tunnel < 300:
        return "blocked"  # redirected away directly, served through the tunnel: Spotify 302 vs 200
    return "unknown"


# Answers 200 over any working connection; if it fails directly, direct failures say nothing about blocks.
CONTROL_URL = "https://www.apple.com/library/test/success.html"


def probe_iface():
    f = DIR / "run.iface"
    i = f.read_text().strip() if f.exists() else ""
    return i if re.fullmatch(r"[a-z]+[0-9]+", i or "") else "en0"


def probe(ids):
    """Check each app's probe URL directly and through the tunnel; merge into probe.json and return the results."""
    import concurrent.futures, socket, time
    iface = probe_iface()
    try:
        socket.if_nametoindex(iface)
    except OSError:
        iface = None
    jobs = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as ex:
        control = ex.submit(fetch_status, CONTROL_URL, "direct", iface) if iface else None
        for k in ids:
            u = APPS[k]["probe"]
            jobs[k] = (ex.submit(fetch_status, u, "direct", iface) if iface else None,
                       ex.submit(fetch_status, u, "tunnel", iface))
        direct_path_ok = bool(control) and isinstance(control.result(), int)
        res = {}
        for k, (d, t) in jobs.items():
            dv = d.result() if d else "iface"
            tv = t.result()
            if d and isinstance(dv, str) and not isinstance(tv, str):
                dv = fetch_status(APPS[k]["probe"], "direct", iface)  # one retry before calling it a block
            res[k] = {"verdict": verdict(dv, tv, direct_path_ok) if d else "unknown", "direct": dv, "tunnel": tv,
                      "time": int(time.time())}
    f = DIR / "probe.json"
    try:
        old = json.loads(f.read_text()) if f.exists() else {}
    except ValueError:
        old = {}
    old = {k: v for k, v in old.items() if k in APPS}
    old.update(res)
    write_atomic(f, json.dumps(old, indent=1))
    return res


def tunnel_enabled():
    """True unless the proxy agent is disabled (enable.sh / disable.sh), as the menu decides it."""
    import os, subprocess
    try:
        out = subprocess.run(["/bin/launchctl", "print-disabled", f"gui/{os.getuid()}"],
                             capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.SubprocessError):
        return True
    return '"local.claude-tunnel.proxy" => disabled' not in out


def probe_results():
    f = DIR / "probe.json"
    try:
        return json.loads(f.read_text()) if f.exists() else {}
    except ValueError:
        return {}


def main():
    a = sys.argv[1:]
    if a[:1] == ["--check-sub"]:
        n = len(servers(pathlib.Path(a[1]).read_text(errors="replace")))
        print(f"OK: subscription has {n} usable servers" if n else "ERROR: no usable servers")
        sys.exit(0 if n else 1)
    if a[:1] == ["--subs"]:
        for n, _, f in slots():
            try:
                k = len(servers(f.read_text(errors="replace")))
            except OSError:
                k = 0
            print(f"{n}\t{k}")
        return
    if a[:1] == ["--apps"]:
        on = chosen_apps()
        for k, x in APPS.items():
            print(f"{k}\t{int(k in on)}\t{x['en']}\t{x['ru']}\t{x['domains'][0]}")
        return
    if a[:1] == ["--catalog"]:  # everything the "What goes through the tunnel" window shows, as JSON
        on, inst, pr = chosen_apps(), installed_apps(), probe_results()
        print(json.dumps({"apps": [{"id": k, "en": x["en"], "ru": x["ru"], "domains": x["domains"],
                                    "on": k in on, "path": inst.get(k, ""), "web": not x["bundles"],
                                    "check": pr.get(k)} for k, x in APPS.items()],
                          "sites": own_sites(), "tunnel": tunnel_enabled()}, ensure_ascii=False))
        return
    if a[:1] == ["--probe"]:
        # default: installed and chosen apps; --probe all: the whole catalog; --probe ID...: those
        inst, on = installed_apps(), chosen_apps()
        ids = list(APPS) if a[1:] == ["all"] else [k for k in a[1:] if k in APPS] if a[1:] else \
            [k for k in APPS if k in inst or k in on]
        for k, r in probe(ids).items():
            x = APPS[k]
            print(f"{k}\t{r['verdict']}\t{int(k in inst)}\t{int(k in on)}\t{x['en']}\t{x['ru']}\t{r['direct']}\t{r['tunnel']}")
        return
    if a[:1] == ["--vpn-apps"]:
        print("\n".join(vpn_apps()))
        return
    if a[:1] == ["--vpn-subs"]:  # never prints the links themselves
        for s in vpn_subs()[0]:
            when = s["at"].strftime("%d.%m %H:%M") if s["at"].year > 1970 else ""
            print(f"{s['id']}\t{s['host']}\t{'' if s['servers'] is None else s['servers']}\t{when}\t{s['name']}"
                  f"\t{int(s['current'])}\t{s['app']}")
        return
    if a[:1] == ["--vpn-why"]:
        print(vpn_subs()[1])
        return
    if a[:1] == ["--vpn-url"]:  # --vpn-url ID FILE: write that subscription's link to FILE (0600)
        s = next((s for s in vpn_subs()[0] if len(a) > 2 and s["id"] == a[1]), None)
        if not s:
            sys.exit(1)
        write_atomic(pathlib.Path(a[2]), s["url"] + "\n")
        return
    if a[:1] == ["--sites"]:
        print("\n".join(own_sites()))
        return
    if a[:1] == ["--norm-site"]:
        d = norm_site(a[1] if len(a) > 1 else "")
        if not d:
            sys.exit(1)
        print(d)
        return
    if a[:1] == ["--listed"]:  # exit 0 if the domain is in the tunnel list as is (what config and PAC must contain)
        sys.exit(0 if len(a) > 1 and a[1] in tunnel_domains() else 1)
    if a[:1] == ["--covered"]:  # exit 0 if the domain already goes through the tunnel
        d = a[1] if len(a) > 1 else ""
        sys.exit(0 if any(d == x or d.endswith("." + x) for x in tunnel_domains()) else 1)
    if a[:1] == ["--pac"]:
        write_atomic(pathlib.Path(a[1]), pac(), 0o644)  # served by the pac agent, holds no secrets
        print("OK: PAC for Claude" + "".join(" + " + x for x in chosen_apps() + own_sites()))
        return
    out = pathlib.Path(a[a.index("--out") + 1]) if "--out" in a else DIR / "config.new"
    cfg, names = build(all_servers())
    write_atomic(out, json.dumps(cfg, indent=2, ensure_ascii=False))
    print(f"OK: {len(names)} servers: " + ", ".join(names))  # the menu parses this line: keep its format


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as e:  # never print tracebacks (could contain config data)
        sys.exit(f"ERROR: internal {type(e).__name__}")
