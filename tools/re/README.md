# APK reverse-engineering tools (REA)

REA (`rea-agents`, MIT, github.com/morluto/rea) is registered in `/.mcp.json` and starts through
`tools/re/rea-mcp.mjs`, which passes it the paths of the tools below.

| Tool | Version | Used by REA for |
|---|---|---|
| apktool | 3.0.3 | decoding manifest, resources, smali |
| jadx + jadx-headless-mcp | 1.5.7 / 0.8.0 | Java/Kotlin decompilation (REA's JADX provider) |
| Android platform-tools (adb) | 37.0.3 | device capture, logcat, pulling installed APKs |
| Ghidra + Temurin JDK 25 | 12.2 / 25.0.5.1 | native `.so` code (Unity IL2CPP, Unreal, NDK) |

Everything is pinned and SHA-256 checked, installed into `.tools/re/` (git-ignored, ~1.4 GB).

- **Cloud sessions:** `.claude/hooks/session-start.sh` runs `install.sh --ghidra` automatically
  (about 50 s on a fresh container, instant afterwards) and puts the tools on PATH.
- **Linux / WSL:** run `tools/re/install.sh` (add `--ghidra` for native code), then restart Claude Code.
- **Windows (native):** install the tools yourself, then set `REA_APKTOOL_COMMAND`, `REA_ADB_PATH`,
  `REA_JADX_MCP_JAR`, `GHIDRA_INSTALL_DIR` and `JAVA_HOME` (JDK 25) before starting Claude Code.

To update a tool, change its version and SHA-256 at the top of `install.sh`.
Check what REA sees with `source .tools/re/env.sh && npx rea-agents@7.0.0 doctor`.
