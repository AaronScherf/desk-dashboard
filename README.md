# Desk Dashboard

See CPU and RAM from Windows laptops and AI quota readings on one tablet page. The dashboard is dependency-free and works with Node.js 22.13 or newer. Quota Desk is optional for hardware monitoring.

## IDE and agent compatibility

The dashboard collects CPU and RAM from Windows independently of your editor. The simplest portable setup is to run the supported command-line agents from a terminal. That works with Vim, IntelliJ, Zed, or no IDE, provided each CLI is installed and signed in and its account exposes the quota windows. Quota Desk supplies the provider integrations, so a different agent may need its own collector.

The tested setup used Zed on Windows. Codex quota came from the signed-in Codex executable bundled with Zed. Gemini quota came from Google's standalone Antigravity CLI. Claude quota worked from a regular Claude Code terminal session using the status-line capture. For Claude Agent threads inside Zed, a local ACP bridge forwarded the thread's quota metadata without issuing an extra Claude request. That bridge is described in [IMPLEMENTATION.md](IMPLEMENTATION.md) and lives outside this repository.

For another IDE, point Quota Desk at the supported executables you actually use. If the editor integration and CLI sign in separately, confirm they use the same account and quota pool. An embedded Claude integration may not run the terminal status line. In that case, use the CLI to populate the card or adapt the integration to forward its quota events if it exposes them.

## 1. Set up the host

Choose the laptop that will serve the dashboard. Clone this repository there and open PowerShell in the clone. Confirm that `node --version` reports 22.13 or later. Use the official [Node.js Windows MSI](https://nodejs.org/en/download) for a system-wide installation. Version managers such as fnm require shell initialization in each new terminal.

```powershell
node dashboard.mjs
```

Open http://127.0.0.1:4320 to preview CPU and RAM. The first CPU sample can take five seconds. Stop the preview with Ctrl+C before starting the LAN listener.

## 2. Add provider quotas (optional)

Install [Quota Desk](https://github.com/isanchez-aguilar/quota-desk) separately on the host. The prototype used 0.1.2. Obtain it from the upstream repository and follow its setup instructions. In the data directory shown by `quota-desk data`, set `lan` to `false` and `nativeSessions` to `false` in `config.json` before starting it. Configure executable paths if the providers are installed outside PATH. Start Quota Desk and open http://127.0.0.1:4318.

- **Codex** uses the signed-in Codex CLI. Confirm that Quota Desk's **Refresh Quotas** shows the windows for your account.
- **Gemini via Antigravity** uses Google's signed-in [Antigravity CLI](https://antigravity.google/docs/cli/getting-started). Install `agy`, sign in with the same account as your IDE, and check the Gemini Models windows in Quota Desk.
- **Claude Code** uses the terminal status-line feed. Follow the [Quota Desk status-line instructions](https://github.com/isanchez-aguilar/quota-desk#claude-code-status-line). If you already use a status line, chain the capture command from your existing script. Run a normal Claude turn and verify the card. A Zed Agent thread uses ACP and needs a separate bridge. The proof of concept is described in [IMPLEMENTATION.md](IMPLEMENTATION.md).

The dashboard reads cached quota snapshots from http://127.0.0.1:4318/api/data and shows source timestamps. It makes no provider requests. Keep Quota Desk local. Its own UI handles Codex and Antigravity refreshes, and Claude updates when its capture receives a reading.

## 3. Open it on the tablet

Run `hostname` and `ipconfig` on the host. In this example the computer is named **workstation** and both network adapters use the private range **192.168.1.x** with mask **255.255.255.0**. Substitute your own name and range throughout. Generate a token only on first setup. If you already have .env, skip the first two lines.

```powershell
$token = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
Set-Content -LiteralPath .env -Encoding ascii -Value "DESK_TOKEN=$token"
$env:DESK_BIND = '192.168.1.*'
node --env-file=.env dashboard.mjs
```

Open http://workstation.local:4320 on the tablet and bookmark it. The tablet's Wi-Fi must allow access to the host. If Windows Firewall blocks access, allow inbound TCP 4320 on the Private profile for the local subnet. Use a trusted LAN. The read-only page has no login and the collector token travels over HTTP. Keep .env private and out of Git.

On Android, enable [Developer options Ã¢â€ â€™ Stay awake](https://developer.android.com/studio/debug/dev-options) and leave the tablet plugged in. Optionally use [App pinning](https://support.google.com/android/answer/9455138) to keep the browser in view.

### Switching between Ethernet and Wi-Fi

The wildcard host setting accepts requests only when both the destination and client IPv4 addresses match the selected private /24 range. It listens across interfaces so a newly connected adapter can take over. For a single fixed interface, use its exact IPv4 address instead. Keep Windows Firewall scoped to trusted private networks, especially if you travel to another network using the same range.

Test the hostname from the tablet and each collector. Local name resolution depends on the network and device. If `.local` fails, use a stable DNS name provided by your router that follows the active interface. A numeric address works for diagnosis but bookmarks pointing to the old IP cannot follow a change. After switching adapters, cached addresses may take time to expire. The tablet keeps the latest cards visible and retries failed requests when JavaScript is available. Without scripting, the page uses a five-second HTML refresh and may require a manual reload after a disconnect.

## 4. Connect another laptop

Clone the repo on the second laptop and privately copy the host's .env into that clone. Open PowerShell there and run:

```powershell
$env:DESK_NAME = 'Laptop B'
node --env-file=.env dashboard.mjs collect http://workstation.local:4320
```

The collector is quiet on success. Leave it running and watch for the second card. Use a unique name for each collector. If you get HTTP 401, confirm both sides are using the same .env. If Node reports an unknown option, check `node --version` and `where.exe node` in that shell.

CPU and RAM sample every five seconds. After 15 seconds without a report, a remote card shows **Offline** and its last contact time. Measurements return automatically when the collector reconnects. The page refreshes itself every five seconds and works without JavaScript. For manual installations, restart the services after reboot. Reuse the existing .env on subsequent launches.

## Read the dashboard

Each laptop starts in **Bars** view. Select **Trend** to see CPU and RAM over the last 15 minutes. Each laptop can use a different view. Bookmark the resulting URL to keep your choices. The host keeps up to 181 samples per laptop in memory. Charts build up after launch and reset when the host restarts.

Quota cards show remaining capacity, with the short window above the weekly window. Check the reading timestamp when a provider has been idle.

## Optional Windows login tasks

Stop any manually started instance of the same role first. Run these commands from a local checkout in Windows PowerShell, replacing the example address and Quota Desk checkout path. Use a shared private subnet for the host and a resolvable hostname for the collector. The host and collector both need their .env files. Keep the checkout in place after setup.

On the host, run:

```powershell
.\startup.ps1 -Role Host -Address '192.168.1.*'
.\startup.ps1 -Role QuotaDesk -QuotaDeskPath C:\tools\quota-desk
```

On the second computer, run:

```powershell
.\startup.ps1 -Role Collector -Address workstation.local -Name 'Laptop B'
```

Each task starts immediately and at that user's sign-in, runs with limited privileges on AC or battery, ignores duplicate task starts, and retries a failed process up to ten times at one-minute intervals. The background launcher waits for Node. Closing the installation terminal is safe. The tasks require a signed-in user and a running Windows Task Scheduler. Network failures during collection are retried by the collector every five seconds.

Check status with `Get-ScheduledTask -TaskName 'Desk Dashboard - *'`. To stop and remove one task, run `.\startup.ps1 -Role Collector -Remove`, substituting Host or QuotaDesk as appropriate. Remove the task before changing the address or moving the checkout, then reinstall it. The dashboard forgets remote names after restart until each collector sends a reading.

### Upgrading an existing Windows installation

Update the checkout on both PCs, preserving the local .env. For a manual copy, include `DashboardLauncher.cs`, `startup.ps1`, `dashboard.mjs` and `index.html`. Run the updated installer with `-Remove` for each installed role before rerunning its setup command above. Keep Quota Desk's data directory in place. Replacing the host process clears the in-memory trend graphs.

The installer uses the Windows .NET Framework C# compiler to build a local Windows application. Task Scheduler runs it directly, and the launcher starts Node without creating a console. No PowerShell window needs to stay open. The launched binary is ignored by Git. Provider tools can still launch separate processes.

## Extend the dashboard

### Add more computers

Run the same collector command on each computer and give each a distinct `DESK_NAME`. Use the same host URL and token. The host currently accepts up to eight remote names and displays its own card alongside them. The name identifies the slot until the host restarts, so reuse a computer's name when reconnecting it. The laptop grid wraps additional cards into rows.

### Add an agent or another quota source

First confirm that the quota source reports the subscription's actual windows, percentages, and reset times. If Quota Desk supports the agent, check its local `/api/data` for the agent ID and the shape of its readings. In [dashboard.mjs](dashboard.mjs), add the ID to the allowlist in `updateQuotas()` and a display name to `graphics()`. If the agent is unsupported, add a Quota Desk integration or a local adapter that exposes the same quota shape. Each reading needs an agent ID, `checkedAt`, and a list of buckets with `label`, `remaining` on a 0 to 100 scale, and `resetsAt`. Preserve the provider's actual windows. Keep provider authentication and collection on the host and expose only the readings the display needs.

### Add a hardware metric

In [dashboard.mjs](dashboard.mjs), collect the metric in `sample()`, validate it in `validReading()`, and explicitly copy it into the remote snapshot in the POST handler. Render it in `graphics()`. Make new fields optional so older collectors and machines without the sensor still work. Compare the result with Task Manager or the source tool on a representative machine.

- **Top CPU process** can help explain busy machines. If you add process attribution, expose only executable names and percentages. Command lines and paths can contain private data.
- **Local GPU and VRAM** are useful for local inference or GPU-heavy work. On Windows, start with the GPU engine and memory performance counters. Identify the adapter and engine you are displaying and report dedicated memory separately. Sample on a slower interval and measure the overhead on the host. Show unavailable when a counter is missing. [Microsoft GPU performance counters](https://learn.microsoft.com/en-us/windows/pix/timing-captures/timing-captures-overview#gpu-utilization-and-presentation-counters)

## License

[MIT](LICENSE). Quota Desk is a separate project with its own license.

Use the **Fullscreen** button to hide browser tabs and the address bar on compatible browsers. Tap **Exit fullscreen** or use the browser exit gesture to restore them. Entering fullscreen requires a tap, and it may need enabling again after reopening the page.
