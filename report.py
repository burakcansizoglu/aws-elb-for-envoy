"""One-page read-only report from the saved test receipts. No AWS credentials needed."""
from html import escape
from pathlib import Path
from statistics import median
import datetime
import json
import sys
from check import verify

mode = sys.argv[1]
if mode not in ("local", "aws") or not __debug__:
    raise SystemExit("Pass local or aws and enable Python assertions")
private = Path(__file__).parent / ".private"
lines = []
totals = []
for phase in ("before", "after"):
    if mode == "local":
        path = private / f"local-{phase}.log"
        rows = [json.loads(v) for v in path.read_text().splitlines() if v.startswith('{"trial"')]
    else:
        path = private / f"aws-{phase}.json"
        rows = json.loads(path.read_text())
    verify(rows, phase)
    totals.append(sum(int(x["match"]) for x in rows))
    for label, route in (("Default", "ordinary"), ("Preview", "preview"), ("Unmapped", "unknown")):
        subset = [r for r in rows if r["route"] == route]
        ok = sum(int(r["match"]) for r in subset)
        code, result = subset[0]["status"], escape(subset[0]["body"])
        m = median(r["ms"] for r in subset)
        badge = 'pass' if ok == 5 else 'fail'
        lines.append(f'<tr class="{badge}"><td>{phase.title()}</td><td>{label}</td><td>{code}</td>'
                     f'<td><code>{result}</code></td><td><span>{ok} / 5</span></td><td>{m:.2f} ms</td></tr>')
label = 'Docker Compose  /  Local Envoy' if mode == 'local' else 'AWS  /  ELB for Envoy  /  eu-west-1'
date = datetime.datetime.fromtimestamp(path.stat().st_mtime, datetime.timezone.utc).strftime('%d %b %Y')
out = private / f"report-{mode}.html"
out.write_text(f"""<!doctype html>
<html lang="en"><meta charset="utf-8"><title>Quote route checks</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
*{{box-sizing:border-box}}body{{margin:0;background:#f1f5fb;font:17px/1.3 "Segoe UI",sans-serif;color:#10243f}}
main{{margin:18px auto;padding:24px 32px;width:min(95%,1100px);background:white;border:1px solid #d5dfec;border-radius:20px}}
header,section{{display:flex;justify-content:space-between;align-items:center;gap:15px}}
header{{color:#24549d;font-weight:650;font-size:15px}}small{{font-size:15px;color:#516581}}
h1{{font-size:32px;margin:12px 0 0;letter-spacing:-.7px}}
p{{margin:6px 0 16px;color:#39516f}}section{{margin:16px 0}}
aside{{flex:1;background:#edf4ff;padding:10px 18px;font-size:16px;border-radius:10px}}
aside:nth-child(2){{background:#fcf1ec;color:#87391b}}
aside:nth-child(3){{background:#daf6ed;color:#006051}}
b{{display:block;font-size:28px;letter-spacing:-.4px}}
table{{width:100%;border-collapse:collapse;font-variant-numeric:tabular-nums}}
th,td{{text-align:left;padding:9px 14px;border-bottom:1px solid #dce5ef}}
th{{background:#152e50;color:#fff;font-size:15px}}
code{{font-size:16px}}span{{padding:3px 12px;border-radius:12px;background:#dff8ef;color:#006154;font-weight:bold}}
.fail{{background:#fff2e8}}.fail span{{background:#ffdfcd;color:#8f3011}}
tr:nth-child(4) td{{border-top:3px solid #bbcce0}}footer{{padding:14px 0 0;color:#455d7a;font-size:15px}}
</style>
<main><header>{label}<small>{date} · UTC</small></header>
<h1>Which handler answered GET /quote?</h1>
<p>Only the preview destination changes. The default route and the 404 control stay the same.</p>
<section><aside>Measured requests<b>30</b></aside><aside>Before · correct results<b>{totals[0]} / 15</b></aside><aside>After · correct results<b>{totals[1]} / 15</b></aside></section>
<table><thead><tr><th>Round</th><th>Request</th><th>HTTP</th><th>Body</th><th>Matches</th><th>Median</th></tr></thead>
<tbody>{''.join(lines)}</tbody></table>
<footer>Five sequential samples per row · New connection per request · No retries · Timings include connection setup.</footer>
</main></html>""", encoding="utf-8")
print(out.name)
