#!/usr/bin/env python3
"""Build the Xray config for the Claude-only tunnel from the provider's Happ subscription (Xray JSON list).
  make-config.py --check-sub FILE   exit 0 if FILE yields >=1 usable server
  make-config.py --out FILE         build from sub.cache into FILE
  make-config.py --pac FILE         write the PAC file for Claude + the apps chosen in apps.txt
  make-config.py --apps             list the optional apps: id, on (1/0), English name, Russian name, first domain (tab-separated)
  make-config.py --sites            list the user's own sites from sites.txt
  make-config.py --listed DOMAIN    exit 0 if DOMAIN is in the tunnel list exactly
  make-config.py --covered DOMAIN   exit 0 if DOMAIN already goes through the tunnel
  make-config.py --norm-site TEXT   print TEXT as a clean domain (from a URL or host), exit 1 if it is not one
The physical interface is a placeholder (__IFACE__), filled in by run.sh at start. Secrets are never printed."""
import copy, json, pathlib, re, sys

DIR = pathlib.Path.home() / ".config/claude-tunnel"
CLAUDE = ["claude.ai", "claude.com", "anthropic.com", "claudeusercontent.com", "claude.site"]
# Optional apps that can also go through the tunnel (menu bar: "Apps through the tunnel").
# The choice is one id per line in apps.txt. Each entry lists whole domains (with subdomains) or exact
# hosts, kept as narrow as the app allows: everything listed here also leaves via the tunnel in browsers.
APPS = {
    # Codex desktop app (ChatGPT.app), Codex CLI, ChatGPT: API, sign-in, web assets
    "openai": ("Codex / ChatGPT (OpenAI)", "Codex / ChatGPT (OpenAI)",
               ["openai.com", "chatgpt.com", "oaistatic.com", "oaiusercontent.com"]),
    # Antigravity: only its own site and the Gemini/Cloud Code API hosts, not google.com or googleapis.com
    # as a whole (that would move Search, YouTube, Gmail, Maps etc. to the tunnel). Google sign-in stays direct.
    "google": ("Antigravity (Google)", "Antigravity (Google)",
               ["antigravity.google", "cloudcode-pa.googleapis.com", "daily-cloudcode-pa.googleapis.com",
                "aicode.googleapis.com", "businessaicode.googleapis.com", "generativelanguage.googleapis.com",
                "aiplatform.googleapis.com"]),
    # bb (getbb.app): its own site/marketplace; its Claude Code agents already use the Claude domains,
    # its Codex agents need the "openai" entry
    "bb": ("bb (getbb.app)", "bb (getbb.app)", ["getbb.app"]),
    "cursor": ("Cursor", "Cursor", ["cursor.sh", "cursor.com", "cursorapi.com"]),
    "windsurf": ("Windsurf / Codeium", "Windsurf / Codeium", ["windsurf.com", "codeium.com", "codeiumdata.com"]),
    # Copilot API only: github.com itself (sign-in, git) stays direct
    "copilot": ("GitHub Copilot", "GitHub Copilot", ["githubcopilot.com", "copilot-proxy.githubusercontent.com"]),
    # Gemini web/app and AI Studio, again without the rest of Google
    "gemini": ("Gemini, AI Studio (Google)", "Gemini, AI Studio (Google)",
               ["gemini.google.com", "aistudio.google.com", "alkalimakersuite-pa.clients6.google.com",
                "generativelanguage.googleapis.com"]),
    "perplexity": ("Perplexity", "Perplexity", ["perplexity.ai", "pplx.ai"]),
    "grok": ("Grok (xAI)", "Grok (xAI)", ["grok.com", "x.ai"]),
    "zed": ("Zed (AI)", "Zed (ИИ)", ["zed.dev"]),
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


def servers(body):
    """Return [(name, outbound)] for single-server, non-blocked profiles."""
    try:
        data = json.loads(body)
    except ValueError:
        return []
    out, seen = [], set()
    for prof in data if isinstance(data, list) else [data]:
        if not isinstance(prof, dict):
            continue
        name = str(prof.get("remarks") or "server")
        proxies = [o for o in prof.get("outbounds", []) if isinstance(o, dict)
                   and o.get("protocol") in ("vless", "vmess", "trojan", "shadowsocks") and not o.get("proxySettings")]
        if len(proxies) != 1 or blocked(name):  # skip AUTO/balancer profiles and unsupported regions
            continue
        o = copy.deepcopy(proxies[0])
        key = json.dumps(o.get("settings"), sort_keys=True)
        if key in seen:
            continue
        seen.add(key)
        out.append((name, o))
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
    for d in CLAUDE + [d for a in chosen_apps() for d in APPS[a][2]] + own_sites():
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


def build(body):
    srv = servers(body)
    if not srv:
        sys.exit("ERROR: no usable servers in subscription")
    outs, tags = [], []
    for name, o in sorted(srv, key=lambda s: s[0]):
        tag = "s-" + re.sub(r"[^\w-]+", "_", name, flags=re.UNICODE).strip("_")[:40]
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
    if pins:
        selector = ["s-" + pins[0] + "."]
        backup = pins[1] if len(pins) > 1 else next(n for n in names + pins if n != pins[0])
        fallback = "s-" + backup + "."
    direct = {"tag": "direct", "protocol": "freedom",
              "streamSettings": {"sockopt": {"interface": "__IFACE__"}}}
    cfg = {
        "log": {"loglevel": "warning"},
        "dns": {"servers": ["8.8.8.8", "1.1.1.1"]},
        "inbounds": [
            {"tag": "in", "listen": "127.0.0.1", "port": 2080, "protocol": "http"},
            {"tag": "in-all", "listen": "127.0.0.1", "port": 2083, "protocol": "socks", "settings": {"udp": False}},
        ],
        "outbounds": [direct, *outs],
        # judged on several recent probes, so one timed-out probe does not move Claude to the backup
        "burstObservatory": {"subjectSelector": ["s-"],
                             "pingConfig": {"destination": "https://claude.ai/cdn-cgi/trace", "interval": "30s",
                                            "sampling": 4, "timeout": "8s"}},
        "routing": {
            "domainStrategy": "AsIs",
            "balancers": [{"tag": "claude", "selector": selector, "strategy": {"type": "leastPing"},
                           "fallbackTag": fallback}],
            "rules": [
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


def main():
    a = sys.argv[1:]
    if a[:1] == ["--check-sub"]:
        n = len(servers(pathlib.Path(a[1]).read_text(errors="replace")))
        print(f"OK: subscription has {n} usable servers" if n else "ERROR: no usable servers")
        sys.exit(0 if n else 1)
    if a[:1] == ["--apps"]:
        on = chosen_apps()
        for k, (en, ru, doms) in APPS.items():
            print(f"{k}\t{int(k in on)}\t{en}\t{ru}\t{doms[0]}")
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
    cfg, names = build((DIR / "sub.cache").read_text(errors="replace"))
    write_atomic(out, json.dumps(cfg, indent=2, ensure_ascii=False))
    print(f"OK: {len(names)} servers: " + ", ".join(names))  # the menu parses this line: keep its format


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as e:  # never print tracebacks (could contain config data)
        sys.exit(f"ERROR: internal {type(e).__name__}")
