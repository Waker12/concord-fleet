# Session 1: Roadmap audit

Start a **new** Claude Code session and paste the prompt below.

## Prompt

```
Compare the HANDOVER.md roadmap (items 1–7) and NEXT_SESSIONS.md against the code with `rg` only. Mark each item done / partial / missing with file references. Update NEXT_SESSIONS.md. No code changes, no tests.
```

## Rules for every session
- Start a new session per item; one PR each; merge before the next.
- Name the files and the one test suite in the prompt.
- Use a cheaper model for 0, 1 and 4.
- Sprites: Claude writes ChatGPT prompts and never draws them.
