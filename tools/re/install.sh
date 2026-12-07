#!/usr/bin/env bash
# Installs the APK reverse-engineering tools that REA (rea-agents) drives.
# Pinned versions, SHA-256 checked, idempotent. Linux x64 (cloud sessions, WSL, Linux PCs).
#
#   tools/re/install.sh            core tools: apktool, jadx, jadx-headless-mcp, adb
#   tools/re/install.sh --ghidra   also Ghidra (+ a JDK it needs) for native .so code
#   tools/re/install.sh --ghidra-only
#
# Installs into .tools/re (git-ignored) or $REA_TOOLS_DIR, and writes env.sh / env.json
# there with the variables REA reads. tools/re/rea-mcp.mjs loads env.json for the MCP server.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DIR="${REA_TOOLS_DIR:-$ROOT/.tools/re}"
mkdir -p "$DIR/bin" "$DIR/dl"

APKTOOL_VER=3.0.3
APKTOOL_SHA=dbf930b076c6b9be08d57c449cacefc3bdd6b71ebd59b3066fc0e1f5b14f9423
JADX_VER=1.5.7
JADX_SHA=1755e4242ade71a077438723689f404079592ec7764a3a0572f98fef94ebcbf3
JHM_VER=0.8.0
JHM_SHA=4b9a01c23845c123c217840182d2b5f2c26a7ca20dec3d08810b310fc80a2372
PT_VER=37.0.3
PT_SHA=214548146cadb2ca3508143d8a1d4be4c59de5bb837253e3ede89ed74cf450d1
GHIDRA_VER=12.2
GHIDRA_DATE=20261016
GHIDRA_SHA=2c2cd776db3c1f6a097ba418922378ac3649cadd5e844a6f5f088ae628a7be67
JDK_MAJOR=25.0.5.1_2
JDK_URL=https://github.com/adoptium/temurin25-binaries/releases/download/jdk-25.0.5.1%2B2/OpenJDK25U-jdk_x64_linux_hotspot_25.0.5.1_2.tar.gz
JDK_SHA=760f91b22c3efc9bd1b64ff950598231be82928cc807e30691a0e7a2995a62c0

core=1; ghidra=0
case "${1:-}" in
  --ghidra) ghidra=1 ;;
  --ghidra-only) core=0; ghidra=1 ;;
  "") ;;
  *) echo "usage: $0 [--ghidra|--ghidra-only]" >&2; exit 2 ;;
esac

# fetch URL SHA256 FILE: download once, verify, keep.
fetch() {
  local url=$1 sha=$2 out="$DIR/dl/$3"
  if [ -f "$out" ] && echo "$sha  $out" | sha256sum --check --status; then return; fi
  echo "re-tools: downloading $3" >&2
  curl -sSfL --retry 3 -o "$out.part" "$url"
  echo "$sha  $out.part" | sha256sum --check --status || { echo "re-tools: checksum mismatch for $3" >&2; rm -f "$out.part"; exit 1; }
  mv "$out.part" "$out"
}
# installed NAME VERSION: true if NAME is already installed at VERSION.
installed() { [ "$(cat "$DIR/.$1.version" 2>/dev/null)" = "$2" ]; }
mark() { echo "$2" > "$DIR/.$1.version"; }

command -v java >/dev/null || { echo "re-tools: Java 17+ is required (apt-get install -y openjdk-21-jre-headless)" >&2; exit 1; }

if [ $core = 1 ]; then
  if ! installed apktool $APKTOOL_VER; then
    fetch "https://github.com/iBotPeaches/Apktool/releases/download/v$APKTOOL_VER/apktool_$APKTOOL_VER.jar" $APKTOOL_SHA "apktool_$APKTOOL_VER.jar"
    mv "$DIR/dl/apktool_$APKTOOL_VER.jar" "$DIR/apktool.jar"
    printf '#!/usr/bin/env bash\nexec java -jar "%s/apktool.jar" "$@"\n' "$DIR" > "$DIR/bin/apktool"
    chmod +x "$DIR/bin/apktool"; mark apktool $APKTOOL_VER
  fi
  if ! installed jadx $JADX_VER; then
    fetch "https://github.com/skylot/jadx/releases/download/v$JADX_VER/jadx-$JADX_VER.zip" $JADX_SHA "jadx-$JADX_VER.zip"
    rm -rf "$DIR/jadx"; unzip -q "$DIR/dl/jadx-$JADX_VER.zip" -d "$DIR/jadx"
    chmod +x "$DIR/jadx/bin/"*; ln -sf "$DIR/jadx/bin/jadx" "$DIR/bin/jadx"; mark jadx $JADX_VER
  fi
  if ! installed jadx-headless-mcp $JHM_VER; then
    fetch "https://github.com/1013503897/jadx-headless-mcp/releases/download/v$JHM_VER/jadx-headless-mcp-$JHM_VER-all.jar" $JHM_SHA "jadx-headless-mcp-$JHM_VER-all.jar"
    mv "$DIR/dl/jadx-headless-mcp-$JHM_VER-all.jar" "$DIR/jadx-headless-mcp.jar"; mark jadx-headless-mcp $JHM_VER
  fi
  if ! installed platform-tools $PT_VER; then
    fetch "https://dl.google.com/android/repository/platform-tools_r$PT_VER-linux.zip" $PT_SHA "platform-tools_r$PT_VER.zip"
    rm -rf "$DIR/platform-tools"; unzip -q "$DIR/dl/platform-tools_r$PT_VER.zip" -d "$DIR"
    ln -sf "$DIR/platform-tools/adb" "$DIR/bin/adb"; mark platform-tools $PT_VER
  fi
  rm -f "$DIR/dl/jadx-$JADX_VER.zip" "$DIR/dl/platform-tools_r$PT_VER.zip"   # unpacked already; jars are copied out. Keeps the install small.
fi

if [ $ghidra = 1 ]; then
  if [ -n "$JDK_URL" ] && ! installed jdk "$JDK_MAJOR"; then
    fetch "$JDK_URL" "$JDK_SHA" "jdk-$JDK_MAJOR.tar.gz"
    rm -rf "$DIR/jdk"; mkdir -p "$DIR/jdk"; tar -xzf "$DIR/dl/jdk-$JDK_MAJOR.tar.gz" -C "$DIR/jdk" --strip-components=1
    rm -f "$DIR/dl/jdk-$JDK_MAJOR.tar.gz"; mark jdk "$JDK_MAJOR"
  fi
  if ! installed ghidra $GHIDRA_VER; then
    fetch "https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_${GHIDRA_VER}_build/ghidra_${GHIDRA_VER}_PUBLIC_$GHIDRA_DATE.zip" $GHIDRA_SHA "ghidra.zip"
    rm -rf "$DIR/ghidra" "$DIR/ghidra_${GHIDRA_VER}_PUBLIC"; unzip -q "$DIR/dl/ghidra.zip" -d "$DIR"
    mv "$DIR/ghidra_${GHIDRA_VER}_PUBLIC" "$DIR/ghidra"; rm -f "$DIR/dl/ghidra.zip"; mark ghidra $GHIDRA_VER
  fi
fi

# Environment REA reads. Written every run so it matches what is installed.
{
  echo "export PATH=\"$DIR/bin:\$PATH\""
  echo "export REA_APKTOOL_COMMAND=\"$DIR/bin/apktool\""
  echo "export REA_ADB_PATH=\"$DIR/platform-tools/adb\""
  echo "export REA_JADX_MCP_JAR=\"$DIR/jadx-headless-mcp.jar\""
  [ -d "$DIR/ghidra" ] && echo "export GHIDRA_INSTALL_DIR=\"$DIR/ghidra\""
  [ -d "$DIR/jdk" ] && echo "export JAVA_HOME=\"$DIR/jdk\""
} > "$DIR/env.sh"
python3 - "$DIR" <<'PY'
import json, os, sys
d = sys.argv[1]; env = {}
for line in open(os.path.join(d, "env.sh")):
    k, v = line[len("export "):].strip().split("=", 1)
    if k != "PATH": env[k] = v.strip('"')
env["REA_TOOLS_BIN"] = os.path.join(d, "bin")
json.dump(env, open(os.path.join(d, "env.json"), "w"), indent=2)
PY
echo "re-tools: ready in $DIR" >&2
