"use strict";
const { test } = require("node:test");
const assert = require("node:assert/strict");
const { spawn } = require("node:child_process");
const path = require("node:path");
const { chromium } = require("playwright");

test("actual preview iframe fits desktop and retains reachable content", { timeout: 120000 }, async () => {
  const child = spawn(process.execPath, ["tools/preview/server.cjs"], {
    cwd: path.resolve(__dirname, "../.."), env: { ...process.env, PREVIEW_PORT: "0" },
    stdio: ["ignore", "pipe", "pipe"]
  });
  let browser;
  try {
    const port = await new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error("preview startup timed out")), 10000);
      let output = "";
      child.stdout.on("data", chunk => {
        output += chunk;
        const match = output.match(/http:\/\/127\.0\.0\.1:(\d+)\//);
        if (match) { clearTimeout(timer); resolve(match[1]); }
      });
      child.once("error", error => { clearTimeout(timer); reject(error); });
      child.once("exit", code => { clearTimeout(timer); reject(new Error(`preview exited ${code}`)); });
    });
    const origin = `http://127.0.0.1:${port}`;
    browser = await chromium.launch({ executablePath: "/usr/bin/chromium", headless: true,
      args: ["--disable-background-networking", "--no-sandbox"] });
    for (const [width, height] of [[1920, 1080], [1600, 900], [1440, 900], [1366, 768],
      [1280, 720], [1024, 768], [768, 1024], [390, 844]]) {
      const context = await browser.newContext({ viewport: { width, height }, serviceWorkers: "block", reducedMotion: "reduce" });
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
        const rows = f.locator("#candidate-rows tr.candidate-row");
        await rows.first().waitFor();
        const frame = page.frames().find(item => item.url().includes("candidate-console.html"));
        const shot = async name => {
          if (process.env.COPILOT_ARTIFACTS_DIR) await page.screenshot({
            path: path.join(process.env.COPILOT_ARTIFACTS_DIR, `workspace-layout-${width}-${name}.png`)
          });
        };
        const outer = await page.evaluate(() => ({
          width: document.documentElement.clientWidth, scrollWidth: document.documentElement.scrollWidth,
          height: document.documentElement.clientHeight, scrollHeight: document.documentElement.scrollHeight,
          iframe: { width: document.querySelector("iframe").clientWidth, height: document.querySelector("iframe").clientHeight }
        }));
        const inner = await frame.evaluate(() => ({
          width: document.documentElement.clientWidth, scrollWidth: document.documentElement.scrollWidth,
          height: document.documentElement.clientHeight, scrollHeight: document.documentElement.scrollHeight
        }));
        console.log(`layout ${width}x${height}: outer=${JSON.stringify(outer)} iframe=${JSON.stringify(inner)}`);
        assert.ok(outer.scrollWidth <= outer.width + 1);
        assert.ok(inner.scrollWidth <= inner.width + 1);
        if (width >= 1280) {
          assert.ok(outer.scrollHeight <= outer.height + 1);
          assert.ok(inner.scrollHeight <= inner.height + 1);
        }
        const alignment = await frame.evaluate(() => {
          const header = document.querySelector("#candidate-browse-view th:nth-child(8)");
          const cell = document.querySelector("#candidate-rows tr.candidate-row td:nth-child(8)");
          const badge = cell.querySelector(".status-badge");
          const box = el => { const r = el.getBoundingClientRect(); return { x: r.x, y: r.y, width: r.width, height: r.height }; };
          return { header: getComputedStyle(header).textAlign, cell: getComputedStyle(cell).textAlign,
            vertical: getComputedStyle(cell).verticalAlign, badgeText: getComputedStyle(badge).textAlign,
            badgeAlign: getComputedStyle(badge).alignItems, badgeJustify: getComputedStyle(badge).justifyContent,
            cellBox: box(cell), badgeBox: box(badge), text: badge.textContent };
        });
        assert.equal(alignment.header, "center");
        assert.equal(alignment.cell, "center");
        assert.equal(alignment.vertical, "middle");
        assert.equal(alignment.badgeText, "center");
        assert.equal(alignment.badgeAlign, "center");
        assert.equal(alignment.badgeJustify, "center");
        assert.ok(Math.abs((alignment.cellBox.x + alignment.cellBox.width / 2) -
          (alignment.badgeBox.x + alignment.badgeBox.width / 2)) < 1);
        await shot("list");
        const listReachable = await f.locator("#candidate-list-panel .table-wrap").evaluate(el => {
          el.scrollTop = el.scrollHeight;
          return el.scrollTop + el.clientHeight >= el.scrollHeight - 1;
        });
        assert.equal(listReachable, true);
        await rows.first().focus();
        await page.keyboard.press("Enter");
        await f.locator("#detail-panel").waitFor({ state: "visible" });
        await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-01", { exact: true }).waitFor();
        if (width >= 1280) {
          const geometry = await frame.evaluate(() => {
            const detail = document.querySelector("#detail-panel");
            const sections = [".workspace-profile", ".workspace-call", ".workspace-schedule"].map(selector => {
              const el = document.querySelector(selector), rect = el.getBoundingClientRect();
              return { x: rect.x, y: rect.y, width: rect.width, height: rect.height,
                client: el.clientHeight, scroll: el.scrollHeight };
            });
            return { sections, detail: [detail.clientHeight, detail.scrollHeight],
              document: [document.documentElement.clientHeight, document.documentElement.scrollHeight] };
          });
          console.log(`panes ${width}: ${JSON.stringify(geometry)}`);
          assert.ok(geometry.document[1] <= geometry.document[0] + 1);
          assert.ok(geometry.sections.every(item => item.width > 0 && item.height > 0));
          assert.ok(geometry.sections[0].x < geometry.sections[1].x && geometry.sections[1].x < geometry.sections[2].x);
          await f.locator(".workspace-history summary").click();
          await f.locator("#status-history-rows").scrollIntoViewIfNeeded();
          assert.ok(await f.locator("#status-history-rows").isVisible());
          await f.locator(".workspace-history summary").click();
          await f.locator("#close-detail").scrollIntoViewIfNeeded();
          assert.ok(await f.locator("#close-detail").isVisible());
        }
        await shot("detail");
        await f.locator("#call-outcome").selectOption("100010000");
        await f.locator("#submit-call").click();
        await f.locator("#notice").getByText(/Waiting Manual Scheduling/).waitFor();
        await f.locator("#preview-composition").selectOption("synthetic");
        await f.locator("#preview-grid button.free").first().scrollIntoViewIfNeeded();
        await f.locator("#preview-grid button.free").first().waitFor();
        await shot("calendar");
        await f.locator("#preview-grid button.free").first().click();
        await f.locator("#preview-book").click();
        await f.locator("#preview-result").getByText(/recorded and read back/).waitFor();
        const scheduled = f.locator("#candidate-rows tr.candidate-row").first().locator("td:nth-child(8) .status-badge");
        await frame.waitForFunction(() => document.querySelector("#candidate-rows tr.candidate-row .status-badge")?.textContent === "Round 1 Scheduled");
        assert.equal(await scheduled.evaluate(el => {
          const style = getComputedStyle(el), range = document.createRange();
          range.selectNodeContents(el);
          return style.textAlign === "center" && style.alignItems === "center" &&
            style.justifyContent === "center" && range.getBoundingClientRect().height <= el.clientHeight;
        }), true);
        await f.locator(".workspace-history summary").click();
        await f.locator("#status-history-rows").scrollIntoViewIfNeeded();
        await shot("history");
        await f.locator("#close-detail").scrollIntoViewIfNeeded();
        page.once("dialog", dialog => dialog.accept());
        await f.locator("#close-detail").click();
        await f.locator("#open-create-candidate").click();
        await f.locator("#candidate-name").waitFor({ state: "visible" });
        await f.locator("#close-create-candidate").scrollIntoViewIfNeeded();
        await f.locator("#close-create-candidate").click();
        assert.deepEqual(external, []);
        assert.deepEqual(errors, []);
      } finally { await context.close(); }
    }
  } finally {
    if (browser) await browser.close();
    child.kill("SIGTERM");
  }
});
