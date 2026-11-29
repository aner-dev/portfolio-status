 # portfolio-status — off-cluster prober for portfolio.athanor.fyi


 [![Probe](https://github.com/aner-dev/portfolio-status/actions/workflows/probe.yml/badge.svg)](https://git
 hub.com/aner-dev/portfolio-status/actions/workflows/probe.yml)

   Scheduled GitHub Actions job (every 5 min, GitHub-hosted runners) that checks
   the public portfolio site and publishes machine-readable results:

   - Live result: [`status.json`](https://aner-dev.github.io/portfolio-status/status.json)
   - Rolling history: [`history.jsonl`](https://aner-dev.github.io/portfolio-status/history.jsonl) (capped
 at 3000 lines ≈ 10 days)

   A `summary.ok: false` in `status.json` means the **site** is down.
   A red Actions run means the **prober** is broken. Stale `generated_at`
   (older than ~15 min) means results stopped flowing — treat as unknown,
   never as healthy.

   Contract and verification evidence live in the homelab repo:
   `docs/portfolio/prober-contract.md` (T6, `odd/tasks/portfolio-site.md`).
