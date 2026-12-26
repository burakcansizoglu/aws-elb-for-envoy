"""Verify the service contract, including an intentional negative control."""
from collections import Counter
import json
from pathlib import Path
import sys
import time
from probe import handler, CASES


def verify(rows, phase):
    assert phase in ("before", "after")
    assert len(rows) == 15
    assert {(r["trial"], r["route"]) for r in rows} == {
        (trial, case[0]) for trial in range(1, 6) for case in CASES}
    print(f"{phase.upper()}   15 requests   no HTTP retries")
    for route, _, _, code, intended in CASES:
        subset = [r for r in rows if r["route"] == route]
        results = Counter((r["status"], r["body"]) for r in subset)
        ok = sum(r["match"] for r in subset)
        expected = "stable" if phase == "before" and route == "preview" else intended
        print(f"{route:10}  expected {intended:7}   matched {ok}/5    "
              + ", ".join(f"{n} x {status} {body}" for (status, body), n in results.items()))
        assert results == {(code, expected): 5} and ok == (5 if expected == intended else 0)


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Enable Python assertions")
    mode = sys.argv[1]
    if mode == "local":
        from probe import probe
        for attempt in range(30):
            try:
                if probe("app", "/quote", {})[:2] == (200, "stable"):
                    break
            except OSError:
                pass
            time.sleep(0.5)
        else:
            raise TimeoutError("Local Envoy never reached the stable handler")
        rows = handler(None, None)
        verify(rows, sys.argv[2])
    else:
        verify(json.loads(Path(sys.argv[2]).read_text()), mode)
