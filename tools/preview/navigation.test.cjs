"use strict";
const { test } = require("node:test");
const assert = require("node:assert/strict");
const { spawn } = require("node:child_process");
const path = require("node:path");
const { chromium } = require("playwright");

test("candidate workspace returns to the list without losing unconfirmed drafts", { timeout: 60000 }, async () => {
  const server = spawn(process.execPath, ["tools/preview/server.cjs"], {
    cwd: path.resolve(__dirname, "../.."), env: { ...process.env, PREVIEW_PORT: "0" },
    stdio: ["ignore", "pipe", "pipe"]
  });
  let browser;
  try {
    const port = await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error("preview startup timed out")), 10000);
      let output = "";
      server.stdout.on("data", chunk => {
        output += chunk;
        const match = output.match(/http:\/\/127\.0\.0\.1:(\d+)\//);
        if (match) { clearTimeout(timer); resolve(match[1]); }
      });
      server.once("error", reject);
      server.once("exit", code => reject(new Error(`preview exited ${code}`)));
    });
    const origin = `http://127.0.0.1:${port}`;
    browser = await chromium.launch({ executablePath: "/usr/bin/chromium", args: ["--no-sandbox"] });
    const context = await browser.newContext({ viewport: { width: 1366, height: 768 }, serviceWorkers: "block" });
    const external = [];
    await context.route("**/*", route => {
      if (new URL(route.request().url()).origin !== origin) {
        external.push(route.request().url());
        return route.abort();
      }
      return route.continue();
    });
    const page = await context.newPage();
    await page.goto(origin);
    const f = page.frameLocator("iframe");
    const rows = f.locator("#candidate-rows tr.candidate-row");
    await rows.first().waitFor();
    await f.locator("#candidate-status-filter").selectOption("active");
    await f.locator("#candidate-next-page").click();
    await f.locator("#candidate-page-info").getByText(/Page 2/).waitFor();
    const pageTwoId = await rows.first().getAttribute("data-candidate-id");
    await rows.first().click();
    await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-11", { exact: true }).waitFor();
    await f.locator("#close-detail").click();
    assert.match(await f.locator("#candidate-page-info").innerText(), /Page 2/);
    assert.equal(await f.locator("#candidate-status-filter").inputValue(), "active");
    assert.equal(await rows.first().getAttribute("data-candidate-id"), pageTwoId);
    assert.equal(await rows.first().evaluate(el => el === document.activeElement), true);
    await f.locator("#candidate-status-filter").selectOption("");
    await f.locator("#candidate-search").fill("Synthetic");
    await page.waitForTimeout(500);
    const id = await rows.first().getAttribute("data-candidate-id");
    await rows.first().focus();
    await page.keyboard.press("Enter");
    await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-01", { exact: true }).waitFor();
    assert.equal(await f.locator("#candidate-list-panel").isVisible(), false);
    await f.locator("#call-notes").fill("Synthetic unsaved draft");
    page.once("dialog", dialog => dialog.dismiss());
    await f.locator("#close-detail").click();
    assert.equal(await f.locator("#call-notes").inputValue(), "Synthetic unsaved draft");
    assert.equal(await f.locator("#detail-panel").isVisible(), true);
    page.once("dialog", dialog => dialog.accept());
    await f.locator("#close-detail").click();
    assert.equal(await f.locator("#candidate-search").inputValue(), "Synthetic");
    assert.equal(await f.locator("#detail-panel").isVisible(), false);
    assert.equal(await rows.first().getAttribute("data-candidate-id"), id);
    assert.equal(await rows.first().evaluate(el => el === document.activeElement), true);
    await rows.first().click();
    await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-01", { exact: true }).waitFor();
    assert.equal(await f.locator("#call-notes").inputValue(), "");
    assert.match(await f.locator("#recruitment-progress").innerText(), /Contact — Current: Need Call Candidate/);
    await f.locator("#call-outcome").selectOption("100010000");
    await f.locator("#submit-call").click();
    await f.locator("#notice").getByText(/Waiting Manual Scheduling/).waitFor();
    await f.locator("#recruitment-progress").getByText(/Scheduling — Current: Waiting Manual Scheduling/).waitFor();
    assert.equal(await f.locator("#detail-panel").getAttribute("data-stage"), "scheduling");
    assert.equal(await f.locator("#call-entry-panel").isVisible(), false);
    assert.match(await f.locator("#call-summary").innerText(), /Latest recorded call: Answered/);
    const schedulingGeometry = await f.locator(".workspace-schedule").evaluate(el => {
      const rect = el.getBoundingClientRect();
      const grid = el.parentElement.getBoundingClientRect();
      return { width: rect.width, gridWidth: grid.width, client: el.clientHeight, scroll: el.scrollHeight };
    });
    console.log(`scheduling geometry: ${JSON.stringify(schedulingGeometry)}`);
    assert.ok(schedulingGeometry.width / schedulingGeometry.gridWidth >= 0.70);
    await f.locator("#preview-grid button.free").first().click();
    await f.locator("#preview-book").click();
    await f.locator("#preview-result").getByText(/recorded and read back/).waitFor();
    await f.locator("#recruitment-progress").getByText(/Interview — Current: Round 1 Scheduled/).waitFor();
    assert.equal(await f.locator("#detail-panel").getAttribute("data-stage"), "interview");
    assert.match(await f.locator("#call-summary").innerText(), /Latest recorded call: Answered/);
    await f.locator(".workspace-history summary").click();
    assert.match(await f.locator("#status-history-rows").innerText(), /Round 1 Scheduled/);
    assert.deepEqual(external, []);
    await context.close();
  } finally {
    if (browser) await browser.close();
    server.kill("SIGTERM");
  }
});
