"use strict";
const { test } = require("node:test");
const assert = require("node:assert/strict");
const { spawn } = require("node:child_process");
const path = require("node:path");
const { chromium } = require("playwright");

test("exclusive composition resets native callbacks and preserves ownership and drafts", { timeout: 90000 }, async () => {
  const server = spawn(process.execPath, ["tools/preview/server.cjs"], {
    cwd: path.resolve(__dirname, "../.."), env: { ...process.env, PREVIEW_PORT: "0" },
    stdio: ["ignore", "pipe", "pipe"]
  });
  let browser;
  try {
    const port = await new Promise((resolve, reject) => {
      let output = "";
      const timer = setTimeout(() => reject(new Error("preview startup timed out")), 10000);
      server.stdout.on("data", chunk => {
        output += chunk;
        const match = output.match(/http:\/\/127\.0\.0\.1:(\d+)\//);
        if (match) { clearTimeout(timer); resolve(match[1]); }
      });
      server.once("error", reject);
      server.once("exit", code => reject(new Error(`preview exited ${code}`)));
    });
    const origin = `http://127.0.0.1:${port}`;
    browser = await chromium.launch({ executablePath: "/usr/bin/chromium", args: ["--no-sandbox", "--disable-background-networking"] });
    const context = await browser.newContext({ serviceWorkers: "block" });
    const external = [], errors = [];
    await context.route("**/*", route => {
      if (new URL(route.request().url()).origin !== origin) {
        external.push(route.request().url()); return route.abort();
      }
      return route.continue();
    });
    const page = await context.newPage();
    page.setDefaultTimeout(10000);
    page.on("pageerror", error => errors.push(error.message));
    await page.goto(origin);
    const f = page.frameLocator("iframe");
    const rows = f.locator("#candidate-rows tr.candidate-row");
    await rows.first().waitFor();
    const frame = page.frames().find(item => item.url().includes("candidate-console.html"));
    const idA = await rows.nth(0).getAttribute("data-candidate-id");
    const idB = await rows.nth(1).getAttribute("data-candidate-id");
    await rows.nth(0).click();
    await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-01", { exact: true }).waitFor();
    await frame.evaluate(() => {
      window.coreDispatches = 0;
      document.addEventListener("preview-core-dispatch", () => { window.coreDispatches++; });
      const original = window.fetch;
      window.capabilityReads = [];
      window.availabilityReads = [];
      window.fetch = async (input, options) => {
        const body = options?.body && JSON.parse(options.body);
        if (body?.ActionType === "GetRound1SchedulingCapabilities") {
          let release;
          const barrier = new Promise(resolve => { release = resolve; });
          window.capabilityReads.push(release);
          await barrier;
          return new Response(JSON.stringify({ ResultCode: "AvailabilityRead", ScopedData: JSON.stringify({
            schemaVersion: 1, providerOperational: true, availabilityRequestEnabled: true,
            manualSchedulingOperational: true
          }) }), { status: 200 });
        }
        if (body?.ActionType === "GetRound1Availability") {
          let release;
          const barrier = new Promise(resolve => { release = resolve; });
          window.availabilityReads.push(release);
          await barrier;
          return new Response(JSON.stringify({ ResultCode: "AvailabilityRead", ScopedData: JSON.stringify({
            schemaVersion: 1, state: "Busy"
          }) }), { status: 200 });
        }
        return original(input, options);
      };
    });
    await f.locator("#call-outcome").selectOption("100010000");
    await f.locator("#submit-call").click();
    await f.locator("#notice").getByText(/Waiting Manual Scheduling/).waitFor();
    await frame.waitForFunction(() => window.capabilityReads.length === 1);
    await frame.evaluate(() => { window.nativePanel = document.getElementById("scheduling-panel"); });
    const surfaceCounts = () => frame.evaluate(() => [
      document.querySelectorAll("#scheduling-panel").length,
      document.querySelectorAll("#preview-workspace").length,
      document.querySelectorAll("#preview-composition").length
    ]);
    assert.deepEqual(await surfaceCounts(), [1, 0, 1]);
    await frame.evaluate(() => { document.getElementById("refresh-button").disabled = true; });
    await f.locator("#preview-composition").selectOption("synthetic");
    assert.equal(await f.locator("#preview-composition").inputValue(), "native");
    assert.deepEqual(await surfaceCounts(), [1, 0, 1]);
    await frame.evaluate(() => {
      document.getElementById("refresh-button").disabled = false;
      window.stopRefresh = event => event.stopImmediatePropagation();
      document.getElementById("refresh-button").addEventListener("click", window.stopRefresh, true);
    });
    await f.locator("#preview-composition").selectOption("synthetic");
    assert.equal(await f.locator("#preview-composition").inputValue(), "native");
    assert.match(await f.locator("#preview-composition-status").innerText(), /reset did not run/);
    await frame.evaluate(() => document.getElementById("refresh-button").removeEventListener("click", window.stopRefresh, true));
    await f.locator("#preview-composition").selectOption("synthetic");
    await f.locator("#preview-candidate").getByText("CAND-SYNTHETIC-01").waitFor();
    assert.deepEqual(await surfaceCounts(), [0, 1, 1]);
    assert.equal(await f.locator("#schedule-round1-button").isVisible(), false);
    assert.equal(await f.locator("#schedule-round1-button").evaluate(button => button.inert), true);
    assert.equal(await f.locator("#reschedule-round1-button").evaluate(button => button.inert), true);
    await f.locator("#preview-composition").focus();
    await page.keyboard.press("Tab");
    assert.notEqual(await frame.evaluate(() => document.activeElement?.id), "schedule-round1-button");
    await frame.evaluate(() => {
      document.getElementById("schedule-round1-button").focus();
      document.getElementById("schedule-round1-button").click();
      document.getElementById("reschedule-round1-button").click();
    });
    assert.notEqual(await frame.evaluate(() => document.activeElement?.id), "schedule-round1-button");
    await frame.evaluate(() => window.nativePanel.querySelector("#scheduling-form").dispatchEvent(
      new Event("submit", { bubbles: true, cancelable: true })));
    await frame.evaluate(() => new Promise((resolve, reject) => {
      const script = document.createElement("script");
      script.src = "/workspace.js";
      script.onload = resolve; script.onerror = reject;
      document.head.appendChild(script);
    }));
    assert.deepEqual(await surfaceCounts(), [0, 1, 1]);
    await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
    await f.locator("#preview-grid button.free").first().click();
    await frame.evaluate(() => { window.previewButton = document.getElementById("preview-book"); });
    await f.locator("#preview-composition").selectOption("native");
    await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
    assert.deepEqual(await surfaceCounts(), [1, 0, 1]);
    assert.equal(await f.locator("#schedule-round1-button").isVisible(), true);
    assert.equal(await f.locator("#schedule-round1-button").evaluate(button => button.inert), false);
    await f.locator("#schedule-round1-button").click();
    await frame.waitForFunction(() => window.capabilityReads.length === 2);
    await frame.evaluate(() => window.capabilityReads[0]());
    await page.waitForTimeout(100);
    assert.match(await f.locator("#scheduling-availability-status").innerText(), /Checking scheduling service capability/);
    assert.equal(await f.locator("#save-schedule").isDisabled(), true);
    await frame.evaluate(() => window.capabilityReads[1]());
    await f.locator('label:has(#scheduling-interview-type-offline)').click();
    const date = new Date(Date.now() + 14 * 86400000);
    while ([0, 6].includes(date.getUTCDay())) date.setUTCDate(date.getUTCDate() + 1);
    await f.locator("#scheduling-date").fill(date.toISOString().slice(0, 10));
    await f.locator("#scheduling-ta").selectOption("33333333-3333-4333-8333-333333333333");
    await f.locator("#scheduling-location").selectOption("44444444-4444-4444-8444-444444444444");
    await frame.waitForFunction(() => window.availabilityReads.length === 1);
    page.once("dialog", dialog => dialog.accept());
    await f.locator("#preview-composition").selectOption("synthetic");
    await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
    await f.locator("#preview-composition").selectOption("native");
    await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
    await f.locator("#schedule-round1-button").click();
    await frame.waitForFunction(() => window.capabilityReads.length === 3);
    await frame.evaluate(() => window.availabilityReads[0]());
    await page.waitForTimeout(100);
    assert.match(await f.locator("#scheduling-availability-status").innerText(), /Checking scheduling service capability/);
    assert.equal(await f.locator("#save-schedule").isDisabled(), true);
    await frame.evaluate(() => window.capabilityReads[2]());
    await f.locator("#scheduling-method").selectOption("manual");
    await f.locator("#scheduling-notes").fill("Synthetic native draft");
    page.once("dialog", dialog => dialog.dismiss());
    await f.locator("#preview-composition").selectOption("synthetic");
    assert.equal(await f.locator("#preview-composition").inputValue(), "native");
    assert.equal(await f.locator("#scheduling-notes").inputValue(), "Synthetic native draft");
    page.once("dialog", dialog => dialog.accept());
    await f.locator("#preview-composition").selectOption("synthetic");
    await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
    await f.locator("#preview-availability").selectOption("free");
    await f.locator("#preview-grid button.free").first().click();
    await f.locator("#preview-book").click();
    await f.locator("#preview-result").getByText(/recorded and read back/).waitFor();
    await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
    await f.locator("#preview-reason").fill("Synthetic retained reason");
    await f.locator("#preview-duration").selectOption("45");
    await f.locator("#preview-composition").selectOption("native");
    await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
    await frame.evaluate(() => window.previewButton.dispatchEvent(new MouseEvent("click", { bubbles: true })));
    await f.locator("#preview-composition").selectOption("synthetic");
    await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
    assert.equal(await f.locator("#preview-reason").inputValue(), "Synthetic retained reason");
    assert.equal(await f.locator("#preview-duration").inputValue(), "45");
    page.once("dialog", dialog => dialog.accept());
    await f.locator("#close-detail").click();
    await rows.nth(1).click();
    await f.locator("#preview-candidate").getByText("CAND-SYNTHETIC-02").waitFor();
    assert.equal(await f.locator("#schedule-round1-button").evaluate(button => button.inert), true);
    assert.equal(await f.locator("#reschedule-round1-button").evaluate(button => button.inert), true);
    await frame.evaluate(() => window.previewButton.dispatchEvent(new MouseEvent("click", { bubbles: true })));
    await f.locator("#close-detail").click();
    await rows.nth(0).click();
    await f.locator("#preview-candidate").getByText("CAND-SYNTHETIC-01").waitFor();
    const counts = await frame.evaluate(([a, b]) => {
      const x = window.previewFixture.snapshot(a), y = window.previewFixture.snapshot(b);
      return { a: [x.schedules.length, x.histories.length, x.receipts.length],
        b: [y.schedules.length, y.histories.length, y.receipts.length], dispatches: window.coreDispatches };
    }, [idA, idB]);
    assert.deepEqual(counts, { a: [1, 3, 1], b: [0, 0, 0], dispatches: 2 });
    assert.deepEqual(await surfaceCounts(), [0, 1, 1]);
    await frame.evaluate(id => window.previewFixture.markUncertain(id), idA);
    await f.locator("#preview-composition").selectOption("native");
    assert.equal(await f.locator("#preview-composition").inputValue(), "synthetic");
    await frame.evaluate(() => document.getElementById("refresh-button").click());
    await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
    await f.locator("#preview-composition").selectOption("native");
    assert.equal(await f.locator("#preview-composition").inputValue(), "synthetic");
    await frame.evaluate(() => window.previewButton.dispatchEvent(new MouseEvent("click", { bubbles: true })));
    const locked = await frame.evaluate(id => window.previewFixture.snapshot(id), idA);
    assert.equal(locked.coreUncertain, true);
    assert.deepEqual([locked.schedules.length, locked.histories.length, locked.receipts.length], [1, 3, 1]);
    assert.equal(await frame.evaluate(() => window.coreDispatches), 2);
    assert.deepEqual(external, []);
    assert.deepEqual(errors, []);
    await context.close();
  } finally {
    if (browser) await browser.close();
    server.kill("SIGTERM");
  }
});
