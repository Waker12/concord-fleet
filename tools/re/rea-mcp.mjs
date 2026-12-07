#!/usr/bin/env node
// Starts the REA MCP server with the tool paths written by tools/re/install.sh.
// Cross-platform (only needs Node). If the tools are not installed, REA still starts
// and reports the missing providers.
import { spawn } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join, delimiter } from "node:path";
import { fileURLToPath } from "node:url";

const REA_VERSION = "7.0.0";
const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const envFile = join(process.env.REA_TOOLS_DIR ?? join(root, ".tools", "re"), "env.json");
const env = { ...process.env };
if (existsSync(envFile)) {
  const extra = JSON.parse(readFileSync(envFile, "utf8"));
  if (extra.REA_TOOLS_BIN) env.PATH = extra.REA_TOOLS_BIN + delimiter + (env.PATH ?? "");
  delete extra.REA_TOOLS_BIN;
  Object.assign(env, extra);
}
const npx = process.platform === "win32" ? "npx.cmd" : "npx";
const child = spawn(npx, ["-y", `rea-agents@${REA_VERSION}`, "mcp"], {
  env, stdio: "inherit", shell: process.platform === "win32",
});
child.on("exit", (code, signal) => process.exit(signal ? 1 : code ?? 0));
for (const s of ["SIGINT", "SIGTERM"]) process.on(s, () => child.kill(s));
