#!/usr/bin/env python3
"""Turn Godot headless logs into concise GitHub Actions annotations and summaries."""
from __future__ import annotations
import os, re, sys
from pathlib import Path

log_path = Path(sys.argv[1] if len(sys.argv) > 1 else os.environ.get("GODOT_QA_LOG", ""))
if not log_path.is_file():
    print(f"No Godot log found at {log_path}; nothing to summarize.")
    raise SystemExit(0)

lines = log_path.read_text(encoding="utf-8", errors="replace").splitlines()
patterns = (
    re.compile(r"(?i)SCRIPT ERROR|Parse Error|Parse error"),
    re.compile(r"(?i)ERROR:|Assertion|assertion failed|FAILED|RESULT FAIL|FAIL:"),
    re.compile(r"(?i)timed out|timeout|exited with code"),
)
hits = [(n, line.strip()) for n, line in enumerate(lines, 1)
        if any(p.search(line) for p in patterns)]
unique, seen = [], set()
for item in hits:
    if item[1] not in seen:
        unique.append(item)
        seen.add(item[1])
    if len(unique) >= 30:
        break

locations = []
loc_re = re.compile(r"(?:res://|)([A-Za-z0-9_./-]+\\.gd):(\\d+)")
for _, line in unique:
    for match in loc_re.finditer(line):
        path = match.group(1)
        if path.startswith("res://"):
            path = "godot/" + path[6:]
        elif not path.startswith("godot/"):
            path = "godot/" + path
        locations.append((path, int(match.group(2)), line))

report = ["## Godot QA diagnostics", "",
          f"- Log: {log_path.name}",
          f"- Diagnostic matches: {len(hits)}"]
if unique:
    report += ["", "### First relevant errors"]
    report += [f"- Log line {n}: {line[:500]}" for n, line in unique]
else:
    report += ["", "No matching Godot error/assertion lines found. Inspect the raw log for the exit cause."]

summary = os.environ.get("GITHUB_STEP_SUMMARY")
if summary:
    with open(summary, "a", encoding="utf-8") as out:
        out.write("\\n".join(report) + "\\n")
for path, line_no, message in locations[:10]:
    safe = message.replace("%", "%25").replace("\\r", "%0D").replace("\\n", "%0A")
    print(f"::error file={path},line={line_no}::{safe}")
print("\\n".join(report))
