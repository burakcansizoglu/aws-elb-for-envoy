"""Only fixed synthetic GET requests. The event cannot select a destination."""
import http.client
import json
import os
import time

CASES = (
    ("ordinary", "/quote", {}, 200, "stable"),
    ("preview", "/quote", {"x-lab-cohort": "preview"}, 200, "preview"),
    ("unknown", "/unmapped", {}, 404, "unknown"),
)


def probe(host, path, headers):
    start = time.monotonic()
    conn = http.client.HTTPConnection(host, timeout=4)
    try:
        conn.request("GET", path, headers=headers)
        response = conn.getresponse()
        text = response.read(64).decode("ascii", "replace").strip()
        result = text if text in ("stable", "preview", "unknown") else "other"
        return response.status, result, round((time.monotonic() - start) * 1000, 2)
    finally:
        conn.close()


def handler(event, context):
    rows = []
    for trial in range(1, 6):
        for name, path, headers, expected_status, expected_body in CASES:
            code, body, ms = probe(os.environ["TARGET"], path, headers)
            row = dict(trial=trial, route=name, status=code, body=body, ms=ms,
                       match=(code == expected_status and body == expected_body))
            rows.append(row)
            print(json.dumps(row, separators=(",", ":")))
    return rows
