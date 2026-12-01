import { chromium } from "playwright";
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

page.on("console", msg => {
  if (msg.type() === "error") consoleErrors.push(msg.text());
});
page.on("pageerror", error => pageErrors.push(String(error)));
page.on("requestfailed", request => failedRequests.push({
  url: request.url(),
  error: request.failure()?.errorText ?? "unknown"
}));

const report = {
  startedAt: new Date().toISOString(),
  url: "http://127.0.0.1:4173/",
  checkpoints: [],
  consoleErrors,
  pageErrors,
  failedRequests
};

try {
  await page.goto(report.url, { waitUntil: "domcontentloaded", timeout: 120000 });
  await page.locator("canvas").waitFor({ state: "visible", timeout: 120000 });
  await page.waitForTimeout(45000); // allow Godot startup and procedural art baking
  await page.screenshot({ path: `${out}/01-main-menu.png`, fullPage: true });
  report.checkpoints.push({
    name: "main-menu",
    canvasCount: await page.locator("canvas").count(),
    canvasBox: await page.locator("canvas").first().boundingBox()
  });

  // The start screen gives keyboard focus to "New campaign".
  await page.keyboard.press("Enter");
  await page.waitForTimeout(12000);
  await page.screenshot({ path: `${out}/02-campaign-battle.png`, fullPage: true });
  report.checkpoints.push({
    name: "campaign-battle",
    canvasCount: await page.locator("canvas").count()
  });

  // Open the strategic map using the documented Tab shortcut.
  await page.keyboard.press("Tab");
  await page.waitForTimeout(2500);
  await page.screenshot({ path: `${out}/03-starmap.png`, fullPage: true });
  report.checkpoints.push({ name: "starmap-open-attempt" });

  // Return to the battle and leave it running to expose delayed runtime errors.
  await page.keyboard.press("Tab");
  await page.waitForTimeout(20000);
  await page.screenshot({ path: `${out}/04-battle-after-observation.png`, fullPage: true });
  report.checkpoints.push({ name: "battle-observed-20s" });
} catch (error) {
  report.failure = String(error?.stack ?? error);
  try {
    await page.screenshot({ path: `${out}/failure.png`, fullPage: true });
  } catch {}
} finally {
  report.finishedAt = new Date().toISOString();
  report.consoleErrors = consoleErrors;
  report.pageErrors = pageErrors;
  report.failedRequests = failedRequests;
  fs.writeFileSync(`${out}/report.json`, JSON.stringify(report, null, 2));
  await browser.close();
}

if (report.failure || pageErrors.length > 0) process.exit(1);
