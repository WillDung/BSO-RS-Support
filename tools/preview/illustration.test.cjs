"use strict";
const { test } = require("node:test");
const assert = require("node:assert/strict");
const { chromium } = require("playwright");
const path = require("node:path");
const { createServer } = require("./server.cjs");

test("isolated scheduling illustration is interactive and makes no requests", { timeout: 120000 }, async () => {
  const server = createServer();
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  const origin = `http://127.0.0.1:${server.address().port}`;
  let browser;
  try {
    browser = await chromium.launch({ executablePath: "/usr/bin/chromium", headless: true,
      args: ["--disable-background-networking", "--no-sandbox"] });
    for (const [label, viewport] of [["desktop", { width: 1440, height: 1000 }], ["narrow", { width: 390, height: 844 }]]) {
      const context = await browser.newContext({ viewport, serviceWorkers: "block", reducedMotion: "reduce" });
      const requests = [], errors = [];
      await context.route("**/*", route => {
        requests.push(route.request().url());
        return new URL(route.request().url()).origin === origin ? route.continue() : route.abort();
      });
      const page = await context.newPage();
      page.on("pageerror", error => errors.push(error.message));
      try {
        await page.goto(origin, { waitUntil: "networkidle" });
        const disclosure = page.locator(".illustration-reference > summary");
        await disclosure.focus();
        await page.keyboard.press("Enter");
        assert.equal(await page.locator(".illustration-reference").evaluate(el => el.open), true);
        assert.match(await page.locator("#illustration").innerText(), /SYNTHETIC · ILLUSTRATIVE ONLY/);
        assert.match(await page.locator("#illustration").innerText(), /Illustrative times · UTC\+07:00/);
        assert.equal(await page.locator("#illustration-grid button").count(), 32);
        assert.equal(await page.locator("#illustration-book").isDisabled(), true);
        const requestCount = requests.length;
        const slot = name => page.getByRole("button", { name, exact: true });

        await slot("09:00, free").focus();
        await page.keyboard.press("Enter");
        assert.match(await page.locator("#illustration-selection").innerText(), /09:00–09:30 · FREE/);
        await page.locator("#illustration-book").click();
        assert.match(await page.locator("#illustration-result").innerText(), /illustration only.*No calendar event/);
        await slot("10:00, busy").click();
        assert.equal(await page.locator("#illustration-book").isDisabled(), true);
        assert.match(await page.locator("#illustration-selection").innerText(), /BUSY/);
        await slot("12:00, unknown").click();
        assert.equal(await page.locator("#illustration-book").isDisabled(), true);
        assert.match(await page.locator("#illustration-selection").innerText(), /UNKNOWN/);
        await page.locator("#illustration-duration").selectOption("60");
        assert.match(await slot("09:15, busy").innerText(), /Busy/);
        assert.equal(await page.locator("#illustration-book").isDisabled(), true);
        await page.locator("#illustration-scenario").selectOption("room-busy");
        assert.equal(await slot("09:00, free").count(), 1);
        await page.getByLabel("Offline", { exact: false }).check();
        assert.equal(await page.locator("#illustration-room-field").isVisible(), true);
        assert.equal(await slot("09:00, busy").count(), 1);
        await page.locator("#illustration-scenario").selectOption("unknown");
        await slot("09:00, unknown").click();
        assert.equal(await page.locator("#illustration-book").isDisabled(), true);
        await page.locator("#illustration-scenario").selectOption("free");
        await slot("16:45, unknown").click();
        assert.equal(await page.locator("#illustration-book").isDisabled(), true);
        await slot("09:00, free").click();
        await page.locator("#illustration-date").fill("");
        assert.equal(await page.locator("#illustration-book").isDisabled(), true);
        await page.locator("#illustration-date").fill("2026-12-07");
        await page.locator("#illustration-scenario").selectOption("mixed");
        await page.locator("#illustration-duration").selectOption("30");
        await slot("09:00, free").click();
        assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth), true);
        if (process.env.COPILOT_ARTIFACTS_DIR) {
          await page.locator("#illustration").screenshot({
            path: path.join(process.env.COPILOT_ARTIFACTS_DIR, `illustrative-scheduling-${label}.png`)
          });
        }
        assert.equal(requests.length, requestCount, `Interaction triggered requests: ${requests.slice(requestCount)}`);
        assert.ok(requests.every(url => new URL(url).origin === origin));
        assert.deepEqual(errors, []);
      } finally { await context.close(); }
    }
  } finally {
    if (browser) await browser.close();
    await new Promise(resolve => server.close(resolve));
  }
});
