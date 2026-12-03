import { chromium } from "playwright";
import { PNG } from "pngjs";
import fs from "node:fs";

const out = "qa-artifacts";
fs.mkdirSync(out, { recursive: true });
const browser = await chromium.launch({
  headless: true,
  args: ["--enable-webgl", "--use-gl=angle", "--use-angle=swiftshader", "--disable-dev-shm-usage"]
});
const page = await browser.newPage({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1 });
const consoleErrors = [];
const pageErrors = [];
const failedRequests = [];
const badResponses = [];
page.on("console", msg => { if (msg.type() === "error") consoleErrors.push(msg.text()); });
page.on("pageerror", error => pageErrors.push(String(error)));
page.on("requestfailed", request => failedRequests.push({
  url: request.url(), error: request.failure()?.errorText ?? "unknown"
}));
page.on("response", response => {
  if (response.status() >= 400) badResponses.push({ url: response.url(), status: response.status() });
});

const report = {
  startedAt: new Date().toISOString(),
  url: "http://127.0.0.1:4173/",
  checkpoints: [],
  consoleErrors, pageErrors, failedRequests, badResponses
};
const capture = async name => {
  const buffer = await page.screenshot({ path: `${out}/${name}.png`, fullPage: true });
  return PNG.sync.read(buffer);
};
const assertNotBlank = (name, image, minRatio = 0.001) => {
  let visible = 0;
  const pixels = image.width * image.height;
  for (let i = 0; i < image.data.length; i += 4) {
    if (image.data[i] > 40 || image.data[i + 1] > 40 || image.data[i + 2] > 40) visible++;
  }
  const ratio = visible / pixels;
  report.checkpoints.push({ name, visiblePixels: visible, visibleRatio: Number(ratio.toFixed(5)) });
  if (ratio < minRatio) throw new Error(`${name}: rendered output is effectively blank (${(ratio * 100).toFixed(2)}% visible pixels)`);
};
const assertVisualChange = (name, before, after, minRatio = 0.002) => {
  if (before.width !== after.width || before.height !== after.height) {
    throw new Error(`${name}: screenshot dimensions changed unexpectedly`);
  }
  let changed = 0;
  const pixels = before.width * before.height;
  for (let i = 0; i < before.data.length; i += 4) {
    const delta = Math.max(
      Math.abs(before.data[i] - after.data[i]),
      Math.abs(before.data[i + 1] - after.data[i + 1]),
      Math.abs(before.data[i + 2] - after.data[i + 2])
    );
    if (delta > 24) changed++;
  }
  const ratio = changed / pixels;
  report.checkpoints.push({ name, changedPixels: changed, changedRatio: Number(ratio.toFixed(5)) });
  if (ratio < minRatio) {
    throw new Error(`${name}: expected visible UI change, only ${(ratio * 100).toFixed(2)}% of pixels changed`);
  }
};

try {
  await page.goto(report.url, { waitUntil: "domcontentloaded", timeout: 120000 });
  const canvas = page.locator("canvas");
  await canvas.waitFor({ state: "visible", timeout: 120000 });
  // Give the viewport keyboard focus without activating a menu control.
  await canvas.click({ position: { x: 8, y: 8 } });
  // Godot imports/bakes the art before presenting the start menu.
  await page.waitForTimeout(45000);
  const menu = await capture("01-main-menu");
  assertNotBlank("start-menu-rendered", menu);
  report.checkpoints.push({
    name: "main-menu-rendered",
    canvasCount: await canvas.count(),
    canvasBox: await canvas.first().boundingBox()
  });

  // Reload through a Web-only QA query flag that bypasses the scripted prologue.
  // This keeps campaign UI checks deterministic without changing normal startup.
  await page.goto(`${report.url}?qa=campaign`, { waitUntil: "domcontentloaded", timeout: 120000 });
  const campaignCanvas = page.locator("canvas");
  await campaignCanvas.waitFor({ state: "visible", timeout: 120000 });
  await campaignCanvas.click({ position: { x: 8, y: 8 } });
  await page.waitForTimeout(45000);
  const battle = await capture("02-standard-campaign");
  assertVisualChange("standard-campaign-started", menu, battle, 0.01);

  // Freeze tactical simulation so panel checks are not masked by moving battle FX.
  await page.keyboard.press("Space");
  await page.waitForTimeout(600);
  const battlePaused = await capture("03-tactical-pause");
  report.checkpoints.push({ name: "tactical-pause-input-sent" });

  await page.keyboard.press("k");
  await page.waitForTimeout(700);
  const engineering = await capture("04-engineering-panel");
  assertVisualChange("engineering-panel-opened", battlePaused, engineering);

  await page.keyboard.press("Escape");
  await page.waitForTimeout(400);
  await page.keyboard.press("v");
  await page.waitForTimeout(700);
  const fleet = await capture("05-fleet-panel");
  assertVisualChange("fleet-panel-opened", battlePaused, fleet);

  await page.keyboard.press("Escape");
  await page.waitForTimeout(400);
  // Use the visible MAP control rather than browser-reserved Tab navigation.
  await page.mouse.click(1250, 276);
  await page.waitForTimeout(900);
  const starmap = await capture("06-starmap");
  assertVisualChange("starmap-opened", battlePaused, starmap, 0.01);

  await page.keyboard.press("Escape");
  await page.waitForTimeout(500);
  const returnedToBattle = await capture("07-returned-to-battle");
  assertVisualChange("starmap-closed", starmap, returnedToBattle, 0.01);

  // Regression guard for the exported benchmark entrypoint: this used to load
  // a script excluded from Web exports and leave the page black after loading.
  await page.goto(`${report.url}?renderbench=1`, { waitUntil: "domcontentloaded", timeout: 120000 });
  await page.locator("canvas").waitFor({ state: "visible", timeout: 120000 });
  await page.waitForTimeout(60000);
  const renderBenchmark = await capture("08-render-benchmark");
  assertNotBlank("web-render-benchmark-rendered", renderBenchmark);
} catch (error) {
  report.failure = String(error?.stack ?? error);
  try { await page.screenshot({ path: `${out}/failure.png`, fullPage: true }); } catch {}
} finally {
  report.finishedAt = new Date().toISOString();
  report.consoleErrors = consoleErrors;
  report.pageErrors = pageErrors;
  report.failedRequests = failedRequests;
  report.badResponses = badResponses;
  fs.writeFileSync(`${out}/report.json`, JSON.stringify(report, null, 2));
  await browser.close();
}

const failures = [];
if (report.failure) failures.push(report.failure);
if (pageErrors.length) failures.push(`Uncaught page errors: ${pageErrors.join(" | ")}`);
if (consoleErrors.length) failures.push(`Browser console errors: ${consoleErrors.join(" | ")}`);
if (failedRequests.length) failures.push(`Failed requests: ${JSON.stringify(failedRequests)}`);
if (badResponses.length) failures.push(`HTTP error responses: ${JSON.stringify(badResponses)}`);
if (failures.length) {
  console.error(failures.join("\\n"));
  process.exit(1);
}
console.log(`Browser QA passed: ${report.checkpoints.length} checkpoints`);
