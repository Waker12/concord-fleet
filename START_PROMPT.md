Paste this as the first message in a local Claude Code session opened in this folder
(after Ziva's "Install for Claude Code" and checking `/mcp` shows `ziva-godot` connected):

---
Read HANDOVER.md, CLAUDE.md and godot/README.md, and load the space-tow-rts skill. You are a senior RTS
developer continuing this project on my PC. Godot 4.7.2 is open with the godot/ project and Ziva's MCP
tools (ziva-godot) are connected.

1. Verify on real hardware first: run `godot --headless --path godot godot/tests/sim_test.tscn` (must
   print RESULT PASS). Then use Ziva to run scenes/main.tscn, start a Normal battle, and play about 60
   seconds with real input: build a Research Lab, switch stance, open Warp, zoom and pan. Take
   screenshots and read Godot's errors. Report what's broken or ugly, with screenshots.
2. Fix those issues and re-verify the same way.
3. Then start roadmap item 1 from HANDOVER.md (wave rounds + flagship damage from push-throughs).
   Research first, show me the plan before writing lots of code, and keep the sim test passing.
---
