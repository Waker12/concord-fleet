---
name: token-saver
description: Keep Claude Code usage low in this repo. Use at the start of any task, when a request looks large (several systems, many files, a "rewrite", "complete", "full brief"), or when a session has run long. Covers session splitting, reading, testing and output habits.
---

# Token saver (Concord Fleet)

## 1. Size the task first
- If the request touches more than one system (e.g. AI + art + CI), more than ~10 files,
  or bundles many deliverables, STOP and propose a split into separate sessions, one
  milestone each, before doing any work. Give the user the list of sessions in order.
- One session = one milestone = one PR.

## 2. Reading
- Never read DEVELOPMENT_HISTORY.md or HANDOVER.md in full: `rg -n "<topic>"` and read only
  the matching section.
- `rg` first, then read only the needed line range. Never dump `sim.gd`, `campaign.gd`,
  `ships.js` or generated JSON whole.
- Don't re-read files already in context or just edited.
- Heavy exploration (many files, only a conclusion needed): use a subagent so the reading
  stays out of the main context.

## 3. Testing
- Follow `godot/TESTING.md`: run the ONE suite matching the change.
- `dev.sh` is quiet; keep it so (`QA_VERBOSE=1` only to debug a failure, and then read only
  the failing lines of the log).
- `qa`, `bench`, Web export, browser and Android checks: once at the end, or when asked.
- Prefer CI results already on the exact commit over re-running locally.

## 4. Commands and output
- Pipe through `tail`/`rg`/`head`; never print big logs, JSON or downloads.
- Commands over ~2 min: `run_in_background` and wait for the completion notice; no
  polling with repeated sleeps.

## 5. Ending a session
- Finish with a short report: changes, tests run with results, what is left.
- Always end by reminding the user: "Start a new session for the next task", and if work
  remains, name the next session's task in one line.
