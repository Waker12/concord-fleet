"""Pack build/web (Godot web export) into build/webpub for hosting as a claude.ai artifact.

The engine (index.wasm) and game pack (index.pck) are gzipped into engine.wasm / pack.wasm (artifacts serve
.wasm and cap binaries at 15 MB); a fetch shim in the page unpacks them. index.js is inlined.
Usage: python godot/tools/pack_web.py   (after exporting the "Web" preset)
"""
import gzip, os, re, shutil

ROOT = os.path.join(os.path.dirname(__file__), "..", "build")
SRC = os.path.join(ROOT, "web")
OUT = os.path.join(ROOT, "webpub")

SHIM = r"""<script>
// Notch / home-bar insets for the game HUD (CSS px).
window.cfSafe = function () {
  var p = getComputedStyle(document.getElementById('safe-probe'));
  return { l: parseFloat(p.paddingLeft) || 0, t: parseFloat(p.paddingTop) || 0, r: parseFloat(p.paddingRight) || 0,
    b: parseFloat(p.paddingBottom) || 0, w: window.innerWidth, h: window.innerHeight };
};
// The engine and game pack ship gzipped (engine.wasm, pack.wasm). Godot's loader is patched to call cfFetch
// instead of fetch; window.fetch itself is never replaced, so nothing else on the page can loop through us.
(function () {
  var nativeFetch = window.fetch.bind(window);
  window.cfFetch = function (file) {
    var url = String(file);
    var map = /index\.wasm(\?|$)/.test(url) ? 'engine.wasm' : (/index\.pck(\?|$)/.test(url) ? 'pack.wasm' : null);
    if (!map) return nativeFetch(file);
    var type = map === 'engine.wasm' ? 'application/wasm' : 'application/octet-stream';
    return nativeFetch(map).then(function (r) {
      if (!r.ok) return r;
      return r.arrayBuffer().then(function (ab) {
        var u = new Uint8Array(ab);
        var out = (u[0] === 0x1f && u[1] === 0x8b)
          ? new Response(new Blob([u]).stream().pipeThrough(new DecompressionStream('gzip'))).arrayBuffer()
          : Promise.resolve(ab);
        return out.then(function (w) { return new Response(w, { status: 200, headers: { 'Content-Type': type } }); });
      });
    });
  };
})();
</script>
"""

HEAD_CSS = """:root { --bg: #000; --fg: #fff; color-scheme: dark; padding: 0 !important; }
html, body { height: 100%; background: var(--bg); color: var(--fg); }
"""
EXTRA_CSS = """#rotate { position: fixed; inset: 0; display: none; z-index: 5; background: #04080f; color: #cfe8ff;
  font: 600 18px system-ui, sans-serif; align-items: center; justify-content: center; text-align: center; padding: 24px; }
@media (orientation: portrait) and (max-width: 900px) { #rotate { display: flex; } }
#safe-probe { position: fixed; inset: 0; pointer-events: none; visibility: hidden;
  padding: env(safe-area-inset-top, 0px) env(safe-area-inset-right, 0px) env(safe-area-inset-bottom, 0px) env(safe-area-inset-left, 0px); }
"""

def main():
    os.makedirs(OUT, exist_ok=True)
    src = open(os.path.join(SRC, "index.html"), encoding="utf-8").read()
    js = open(os.path.join(SRC, "index.js"), encoding="utf-8").read()
    hook = "return fetch(file).then(function (response) {"
    assert js.count(hook) == 1, "Godot loader changed: update the cfFetch hook"
    js = js.replace(hook, "return cfFetch(file).then(function (response) {")
    style = re.search(r"<style>(.*?)</style>", src, re.S).group(1)
    body = re.search(r"<body>(.*?)</body>", src, re.S).group(1).replace('<script src="index.js"></script>', "")
    cfg = re.search(r"<script>(.*?)</script>", body, re.S).group(0)
    body = body.replace(cfg, "")
    page = ("<title>Concord Fleet</title>\n<style>\n" + HEAD_CSS + style + EXTRA_CSS + "</style>\n"
            + '<div id="safe-probe"></div><div id="rotate">Turn your phone sideways to play Concord Fleet.</div>'
            + body + SHIM + "<script>\n" + js + "\n</script>\n" + cfg)
    open(os.path.join(OUT, "concord-fleet.html"), "w", encoding="utf-8").write(page)
    for a, b in [("index.wasm", "engine.wasm"), ("index.pck", "pack.wasm")]:
        with open(os.path.join(SRC, a), "rb") as fi, gzip.open(os.path.join(OUT, b), "wb", 9) as fo:
            shutil.copyfileobj(fi, fo)
    for w in ["index.audio.worklet.js", "index.audio.position.worklet.js"]:
        shutil.copy(os.path.join(SRC, w), os.path.join(OUT, w))
    for f in sorted(os.listdir(OUT)):
        print(f, os.path.getsize(os.path.join(OUT, f)))

if __name__ == "__main__":
    main()
