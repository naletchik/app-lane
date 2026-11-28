function FindProxyForURL(url, host) {
  var d = ["claude.ai", "claude.com", "anthropic.com", "claudeusercontent.com", "claude.site"];
  for (var i = 0; i < d.length; i++) {
    if (host == d[i] || dnsDomainIs(host, "." + d[i])) return "PROXY 127.0.0.1:2080";
  }
  return "DIRECT";
}
