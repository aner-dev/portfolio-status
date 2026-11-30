#!/usr/bin/env bash
# Off-cluster availability prober for portfolio.athanor.fyi (homelab T6).
#
# Design (S2: no shared fate):
# - Runs on GitHub-hosted runners (ubuntu-latest), never on the homelab node.
# - Only dependencies: public HTTPS to the site + the runner's clock.
# - A DOWN site is a result, not a crash: this script ALWAYS exits 0 after
#   writing status.json, so the workflow commits and publishes the outage.
#   A non-zero exit means the PROBER itself broke (red Actions run = visible).
#
# Usage: ./probe.sh [OUT_DIR]   (env: BASE_URL override for simulated-down tests)
set -euo pipefail

OUT_DIR="${1:-.}"
BASE_URL="${BASE_URL:-https://portfolio.athanor.fyi}"
RUN_ID="${GITHUB_RUN_ID:-local-$(date +%s)}"
RUNNER="${RUNNER_LABEL:-github-hosted}"

TARGETS=("/" "/about" "/colophon")
MAX_TIME=20

mkdir -p "$OUT_DIR"
TS="$(date -u +%FT%TZ)"
TMP_RESULTS="$(mktemp)"
TMP_BODIES="$(mktemp -d)"

for path in "${TARGETS[@]}"; do
  url="${BASE_URL}${path}"
  body_file="$TMP_BODIES/$(echo "$path" | tr '/' '_').body"
  if out="$(curl -sS -o "$body_file" ${PROBE_KEY:+-H "X-Probe-Key: $PROBE_KEY"} -w '%{http_code} %{time_total}' --max-time "$MAX_TIME" "$url" 2>/dev/null)"; then
    code="${out%% *}"
    total="${out##* }"
  else
    code="000"
    total="0"
  fi
  # ok = any 2xx/3xx; everything else (4xx/5xx/timeout/DNS) counts as down.
  if [[ "$code" =~ ^[23][0-9][0-9]$ ]]; then ok="true"; else ok="false"; fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$path" "$url" "$code" "$total" "$ok" "$body_file" >> "$TMP_RESULTS"
done

python3 - "$TMP_RESULTS" "$OUT_DIR/status.json" "$OUT_DIR/history.jsonl" "$TS" "$RUN_ID" "$RUNNER" <<'EOF'
import json, sys
results_path, out_path, hist_path, ts, run_id, runner = sys.argv[1:7]
checks = []
for line in open(results_path):
    path, url, code, total, ok, body_file = line.rstrip("\n").split("\t")
    try:
        ms = int(float(total) * 1000)
    except ValueError:
        ms = -1
    entry = {
        "name": path,
        "url": url,
        "ok": ok == "true",
        "http_code": int(code) if code.isdigit() else 0,
        "time_ms": ms,
    }
    if entry["ok"] is False:
        try:
            hint = open(body_file, errors="replace").read(200)
        except OSError:
            hint = ""
        entry["body_hint"] = hint
    checks.append(entry)
failing = sorted(c["name"] for c in checks if not c["ok"])
doc = {
    "schema_version": 1,
    "generated_at": ts,
    "prober": {"name": "portfolio-status", "run_id": str(run_id), "runner": runner},
    "checks": checks,
    "summary": {"ok": not failing, "failing": failing},
}
json.dump(doc, open(out_path, "w"), indent=2)
open(out_path, "a").write("\n")
history = {"t": ts, "run_id": str(run_id), "ok": doc["summary"]["ok"],
           "failing": failing,
           "codes": {c["name"]: c["http_code"] for c in checks}}
with open(hist_path, "a") as fh:
    fh.write(json.dumps(history) + "\n")
EOF

# Cap rolling history (3000 lines ~= 10 days at 5-min cadence).
HIST="$OUT_DIR/history.jsonl"
if [ "$(wc -l < "$HIST")" -gt 3000 ]; then
  tail -n 3000 "$HIST" > "$HIST.tmp" && mv "$HIST.tmp" "$HIST"
fi
rm -f "$TMP_RESULTS"
rm -rf "$TMP_BODIES"

python3 -c "import json; d=json.load(open('$OUT_DIR/status.json')); print('prober result:', d['summary'])"
