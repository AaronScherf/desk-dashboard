Ã¯Â»Â¿# Implementation summary

The project started as a search for a free dashboard for two Windows laptops and a tablet. Quota Desk already provided the provider integrations. This repo supplies the Windows hardware collector and a tablet view that reads the quota snapshots over loopback.

## Quota integration

- Quota Desk 0.1.2 passed all 29 upstream tests in the prototype checkout. Session scanning and its LAN listener were disabled.
- Codex returned live five-hour and weekly readings through its app server. Antigravity returned the two Gemini Models windows through `agy`.
- Claude Code's terminal status-line wrapper kept the user's existing display and forwarded quota fields. A terminal turn verified both windows.
- Zed thread notifications contained the Claude subscription windows in `usage_update` metadata under `_claude/rateLimit.unifiedWindows`. A local custom Zed agent wrapped the installed ACP adapter, relayed normal messages, and saved only the quota windows. Its fixture, real handshake, and live thread reading were verified. It required no extra Claude request. This local bridge is outside the dashboard repository. A fresh clone can use the upstream Claude terminal integration. Packaging the Zed bridge as an optional component is separate work.

## Dashboard and rollout

- The host and second collector use Node's built-in OS readings. The collector submits snapshots with a shared token. The page exposes CPU and RAM, quota windows, reset countdowns, and timestamps. The host caches the latest readings in memory.
- The initial browser-drawn bars flashed or disappeared on the user's tablet. The final page uses server-rendered bars and a five-second HTML refresh. The owner confirmed the bars remained visible.
- The second laptop initially picked up Node 12. The newer fnm installation was active only in its initialized shell. A system-wide Node upgrade resolved the issue, and the owner confirmed both laptops appeared.
- The host served the page over Ethernet and the tablet reached it over Wi-Fi. The owner confirmed that Android's keep-awake setup worked.

The prototype verified a live host with all three quota sources, registration of a synthetic collector, and rejection of unauthenticated collector submissions. The owner later verified the actual two-laptop display and tablet. A side-by-side Task Manager accuracy comparison and sustained resource measurements remain unrecorded. The optional Windows login tasks run the host, collector and Quota Desk under the signed-in user. Both host tasks were observed running. The second laptop sent fresh readings after the collector setup. A reboot and forced crash recovery remain untested.

## Display updates

The server now renders independent 15-minute CPU and RAM charts for each laptop. The selected views travel in the page URL, so the tablet can refresh without client-side scripting. An isolated collector test verified that stale measurements disappear after 15 seconds and return when the collector reconnects. The host keeps rendering its own metrics and quotas while a remote laptop is offline.

## Moving between network adapters

Binding the server to a single Ethernet address caused a restart to fail after the host moved to Wi-Fi. The host now supports an explicit private /24 range and collectors can target a hostname. The tablet retries page reads and retains the last server-rendered graphics. On the host, a local-name request succeeded and an out-of-range loopback request was rejected. Actual roaming and tablet name resolution need verification on each network.

The original scheduled tasks ran PowerShell in hidden mode. The Windows launcher now starts Node without a console. The host and Quota Desk processes were verified under that launcher. The source of every intermittent popup was never established.
