# Agent protocol

Keep this repository usable from a fresh clone. The [README](README.md) describes setup and [IMPLEMENTATION.md](IMPLEMENTATION.md) records the prototype and evidence.

- Keep runtime settings, real account readings, prompts, access tokens, and machine-specific paths out of Git. Keep .env and runtime logs ignored. Review author email metadata before any public release.
- Keep Quota Desk on loopback. The dashboard reads cached quota snapshots and serves a read-only page. Authenticate collector submissions and avoid adding provider credentials or transcript access.
- Preserve the server-rendered graphics and automatic refresh for older tablet browsers.
- Verify the page, local CPU and RAM, live quota windows, an authenticated collector submission, and rejection without a token. Mark synthetic checks separately from results observed on the physical hardware.
- Get owner authorization before publishing a remote or changing startup behavior.
