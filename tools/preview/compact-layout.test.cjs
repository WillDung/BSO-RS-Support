"use strict";
const { test } = require("node:test");
const assert = require("node:assert/strict");
const { spawn } = require("node:child_process");
const path = require("node:path");
const { chromium } = require("playwright");

test("compact desktop scheduling preserves width and reachable controls", { timeout: 90000 }, async () => {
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
    for (const [width, height] of [[1920, 1080], [1366, 768], [1280, 720]]) {
      const context = await browser.newContext({ viewport: { width, height }, serviceWorkers: "block" });
      const external = [], errors = [];
      await context.route("**/*", route => {
        if (new URL(route.request().url()).origin !== origin) {
          external.push(route.request().url()); return route.abort();
        }
        return route.continue();
      });
      try {
        const page = await context.newPage();
        page.setDefaultTimeout(10000);
        page.on("pageerror", error => errors.push(error.message));
        await page.goto(origin);
        const f = page.frameLocator("iframe");
        await f.locator("#candidate-rows tr.candidate-row").first().click();
        await f.locator("#call-outcome").selectOption("100010000");
        await f.locator("#submit-call").click();
        await f.locator("#notice").getByText(/Waiting Manual Scheduling/).waitFor();
        const frame = page.frames().find(item => item.url().includes("candidate-console.html"));
        const measure = async name => {
          const geometry = await frame.evaluate(() => {
            const pane = document.querySelector(".workspace-schedule");
            const grid = pane.parentElement;
            const rect = pane.getBoundingClientRect(), gridRect = grid.getBoundingClientRect();
            return { width: rect.width, gridWidth: gridRect.width, client: pane.clientHeight,
              scroll: pane.scrollHeight, docWidth: document.documentElement.clientWidth,
              docScrollWidth: document.documentElement.scrollWidth };
          });
          console.log(`${width}x${height} ${name}: ${JSON.stringify(geometry)}`);
          assert.ok(geometry.width / geometry.gridWidth >= .70 && geometry.width / geometry.gridWidth <= .75);
          assert.ok(geometry.docScrollWidth <= geometry.docWidth + 1);
        };
        await measure("native");
        await f.locator("#schedule-round1-button").click();
        await f.locator("#scheduling-form").scrollIntoViewIfNeeded();
        assert.ok(await f.locator("#scheduling-form").isVisible());
        await f.locator("#scheduling-method").selectOption("manual");
        await f.locator("label:has(#scheduling-interview-type-offline)").click();
        const future = new Date(Date.now() + 14 * 86400000);
        while ([0, 6].includes(future.getUTCDay())) future.setUTCDate(future.getUTCDate() + 1);
        await f.locator("#scheduling-date").fill(future.toISOString().slice(0, 10));
        await f.locator("#scheduling-location").selectOption("44444444-4444-4444-8444-444444444444");
        await f.locator("#scheduling-time").fill("09:10");
        await f.locator("#scheduling-end-time").fill("09:50");
        const manualVisibility = await frame.evaluate(() => {
          const pane = document.querySelector(".workspace-schedule");
          pane.scrollTop = 0;
          const bounds = pane.getBoundingClientRect();
          return Object.fromEntries(["scheduling-manual-warning", "scheduling-time",
            "scheduling-end-time", "save-schedule"].map(id => {
            const rect = document.getElementById(id).getBoundingClientRect();
            return [id, rect.top >= bounds.top && rect.bottom <= bounds.bottom];
          }));
        });
        console.log(`${width}x${height} native manual at pane top: ${JSON.stringify(manualVisibility)}`);
        const manualPane = await frame.evaluate(() => {
          const pane = document.querySelector(".workspace-schedule");
          return { client: pane.clientHeight, scroll: pane.scrollHeight,
            requiredHeight: pane.scrollHeight, width: pane.clientWidth };
        });
        console.log(`${width}x${height} populated native manual pane: ${JSON.stringify(manualPane)}`);
        if (width === 1366) assert.ok(manualPane.scroll <= 501);
        if (width === 1280) assert.ok(manualPane.scroll <= 516);
        assert.equal(await f.locator("#save-schedule").isEnabled(), true);
        if (width === 1920) assert.ok(Object.values(manualVisibility).every(Boolean));
        const nativeGeometry = await frame.evaluate(() => Array.from(
          document.querySelectorAll(".workspace-schedule > *, #scheduling-panel > *, #scheduling-form > *"),
          element => {
            const rect = element.getBoundingClientRect();
            return { id: element.id || element.className || element.tagName,
              top: Math.round(rect.top), height: Math.round(rect.height) };
          }).filter(item => item.height));
        console.log(`${width}x${height} native manual children: ${JSON.stringify(nativeGeometry)}`);
        console.log(`${width}x${height} manual validation: ${await f.locator("#scheduling-validation-status").textContent()}`);
        page.once("dialog", dialog => dialog.accept());
        await f.locator("#preview-composition").selectOption("synthetic");
        await f.locator("#preview-date").fill(future.toISOString().slice(0, 10));
        await f.locator("#preview-grid button.free").first().waitFor();
        await measure("synthetic");
        const outerGeometry = await page.evaluate(() => Object.fromEntries(
          ["header", "iframe", ".illustration-reference"].map(selector => {
            const element = document.querySelector(selector), rect = element.getBoundingClientRect();
            const style = getComputedStyle(element);
            return [selector, { top: rect.top, height: rect.height, flex: style.flex, minHeight: style.minHeight, overflow: style.overflow }];
          })));
        const innerGeometry = await frame.evaluate(() => Object.fromEntries(
          [".shell", ".page-header", "#notice", "#detail-panel", "#detail-panel > .section-heading",
            ".recruitment-progress", ".workspace-grid", ".workspace-profile", ".workspace-call",
            ".workspace-schedule", ".workspace-history", "#preview-scheduling-mount", "#preview-workspace",
            "#preview-grid", "#preview-book"].map(selector => {
            const element = document.querySelector(selector), rect = element.getBoundingClientRect();
            const style = getComputedStyle(element);
            return [selector, { top: rect.top, height: rect.height, client: element.clientHeight,
              scroll: element.scrollHeight, minHeight: style.minHeight, flex: style.flex,
              gridRows: style.gridTemplateRows, overflow: style.overflow }];
          })));
        console.log(`${width}x${height} geometry: ${JSON.stringify({ outerGeometry, innerGeometry })}`);
        const visibility = await frame.evaluate(() => {
          const pane = document.querySelector(".workspace-schedule");
          pane.scrollTop = 0;
          const bounds = pane.getBoundingClientRect();
          return Object.fromEntries(["preview-grid", "preview-book"].map(id => {
            const rect = document.getElementById(id).getBoundingClientRect();
            return [id, rect.top >= bounds.top && rect.bottom <= bounds.bottom];
          }));
        });
        console.log(`${width}x${height} synthetic at pane top: ${JSON.stringify(visibility)}`);
        assert.deepEqual(visibility, { "preview-grid": true, "preview-book": true });
        assert.equal(await f.locator("#preview-grid button").evaluateAll(buttons =>
          buttons.filter(button => button.scrollWidth > button.clientWidth).length), 0);
        for (const selector of ["#preview-mode", "#preview-ta", "#preview-date", "#preview-duration",
          "#preview-availability", "#preview-grid button.free", "#preview-book", "#preview-result"]) {
          const control = f.locator(selector).first();
          await control.scrollIntoViewIfNeeded();
          assert.ok(await control.isVisible(), selector);
        }
        await f.locator("#preview-mode").selectOption("offline");
        const offline = await frame.evaluate(() => {
          const pane = document.querySelector(".workspace-schedule");
          pane.scrollTop = 0;
          const bounds = pane.getBoundingClientRect();
          return Object.fromEntries(["preview-room", "preview-grid", "preview-book"].map(id => {
            const rect = document.getElementById(id).getBoundingClientRect();
            return [id, rect.top >= bounds.top && rect.bottom <= bounds.bottom];
          }));
        });
        console.log(`${width}x${height} offline at pane top: ${JSON.stringify(offline)}`);
        assert.deepEqual(offline, { "preview-room": true, "preview-grid": true, "preview-book": true });
        await f.locator("#preview-grid button.free").first().click();
        await f.locator("#preview-book").click();
        await f.locator("#preview-result").getByText(/recorded and read back/).waitFor();
        await measure("interview");
        assert.equal(await f.locator("#detail-panel").getAttribute("data-stage"), "interview");
        assert.deepEqual(external, []);
        assert.deepEqual(errors, []);
      } finally { await context.close(); }
    }
  } finally {
    if (browser) await browser.close();
    server.kill("SIGTERM");
  }
});
