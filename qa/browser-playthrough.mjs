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
page.on("console", msg => { if (msg.type() === "error") consoleErrors.push(msg.text()); });
page.on("pageerror", error => pageErrors.push(String(error)));
page.on("requestfailed", request => failedRequests.push({
  url: request.url(), error: request.failure()?.errorText ?? "unknown"
}));

const report = {
  startedAt: new Date().toISOString(),
  url: "http://127.0.0.1:4173/",
  checkpoints: [],
  consoleErrors, pageErrors, failedRequests
};
const snap = async name => {
  await page.waitForTimeout(1800);
  await page.screenshot({ path: `${out}/${name}.png`, fullPage: true });
};
try {
  await page.goto(report.url, { waitUntil: "domcontentloaded", timeout: 120000 });
  const canvas = page.locator("canvas");
  await canvas.waitFor({ state: "visible", timeout: 120000 });
  await page.waitForTimeout(45000);
  await snap("01-main-menu");
  report.checkpoints.push({ name: "main-menu", canvasCount: await canvas.count(), canvasBox: await canvas.first().boundingBox() });

  // Start a normal campaign.
  await page.keyboard.press("Enter");
  await page.waitForTimeout(10000);
  await snap("02-campaign-battle");
  report.checkpoints.push({ name: "campaign-started" });

  // Test direct flagship movement and captain active abilities.
  await page.mouse.click(690, 390);
  await page.keyboard.press("q");
  await page.keyboard.press("e");
  await page.waitForTimeout(4000);
  await snap("03-movement-and-abilities");
  report.checkpoints.push({ name: "movement-overdrive-distress-inputs-sent" });

  // Open engineering, capture the actual panel, then close it.
  await page.keyboard.press("k");
  await page.waitForTimeout(1200);
  await snap("04-engineering-panel");
  report.checkpoints.push({ name: "engineering-opened" });
  await page.keyboard.press("Escape");
  await page.waitForTimeout(700);

  // Open fleet management and capture its UI.
  await page.keyboard.press("v");
  await page.waitForTimeout(1200);
  await snap("05-fleet-panel");
  report.checkpoints.push({ name: "fleet-management-opened" });
  await page.keyboard.press("Escape");
  await page.waitForTimeout(700);

  // Navigate to an adjacent sector using the game's documented N + Enter map controls.
  await page.keyboard.press("Tab");
  await page.waitForTimeout(1800);
  await snap("06-starmap-before-jump");
  await page.keyboard.press("n");
  await page.waitForTimeout(500);
  await snap("07-starmap-neighbour-selected");
  await page.keyboard.press("Enter");
  await page.waitForTimeout(18000);
  await snap("08-after-sector-jump");
  report.checkpoints.push({ name: "neighbour-selection-and-jump-inputs-sent" });

  // Reopen the map to record the resulting sector and campaign turn.
  await page.keyboard.press("Tab");
  await page.waitForTimeout(1500);
  await snap("09-starmap-after-jump");
  report.checkpoints.push({ name: "post-jump-starmap-opened" });
  await page.keyboard.press("Tab");
  await page.waitForTimeout(15000);
  await snap("10-battle-after-observation");
  report.checkpoints.push({ name: "post-jump-battle-observed-15s" });

  // Advance the campaign clock once from Phobos and verify the turn changes.
  await page.keyboard.press("Tab");
  await page.waitForTimeout(1200);
  await page.mouse.click(1090, 441); // Wait 1 turn button in the starmap sidebar.
  await page.waitForTimeout(12000);
  await snap("11-after-waiting-one-turn");
  report.checkpoints.push({ name: "wait-one-turn-input-sent" });

  // Select Luna on the map and attempt a second adjacent-sector jump.
  await page.mouse.click(226, 355);
  await page.waitForTimeout(1000);
  await snap("12-luna-selected");
  await page.mouse.click(1090, 385); // Jump button when a reachable sector is selected.
  await page.waitForTimeout(18000);
  await snap("13-second-sector-jump");
  report.checkpoints.push({ name: "second-sector-jump-input-sent" });

  // Confirm the current sector on the map, then observe another battle window.
  await page.keyboard.press("Tab");
  await page.waitForTimeout(1500);
  await snap("14-starmap-after-second-jump");
  report.checkpoints.push({ name: "second-jump-map-opened" });
  await page.keyboard.press("Tab");
  await page.waitForTimeout(20000);
  await snap("15-second-battle-observation");
  report.checkpoints.push({ name: "second-battle-observed-20s" });
} catch (error) {
  report.failure = String(error?.stack ?? error);
  try { await page.screenshot({ path: `${out}/failure.png`, fullPage: true }); } catch {}
} finally {
  report.finishedAt = new Date().toISOString();
  report.consoleErrors = consoleErrors;
  report.pageErrors = pageErrors;
  report.failedRequests = failedRequests;
  fs.writeFileSync(`${out}/report.json`, JSON.stringify(report, null, 2));
  await browser.close();
}
if (report.failure || pageErrors.length > 0) process.exit(1);
