const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const { chromium } = require("playwright");

test("native interview type segments fill desktop and mobile widths and support keyboard states", async () => {
  const directory = path.join(__dirname, "..", "..", "solutions", "CandidateConsole", "WebResources", "os_", "bso");
  const html = fs.readFileSync(path.join(directory, "candidate-console.html"), "utf8");
  const css = fs.readFileSync(path.join(directory, "candidate-console.css"), "utf8");
  const group = html.match(/<fieldset id="scheduling-interview-type"[\s\S]*?<\/fieldset>/);
  assert.ok(group);
  const browser = await chromium.launch({ headless: true });
  try {
    const page = await browser.newPage();
    await page.route("**/*", (route) => route.abort());
    await page.setContent(`<style>${css}</style><main style="width:100%">${group[0]}</main>`);
    const online = page.locator("#scheduling-interview-type-online");
    const offline = page.locator("#scheduling-interview-type-offline");
    const labels = page.locator(".segmented-option");
    for (const width of [1200, 320]) {
      await page.setViewportSize({ width, height: 800 });
      const container = await page.locator(".segmented-control").boundingBox();
      const field = await page.locator("#scheduling-interview-type").boundingBox();
      const first = await labels.nth(0).boundingBox();
      const second = await labels.nth(1).boundingBox();
      assert.ok(Math.abs(container.width - field.width) < 1);
      assert.ok(Math.abs(first.width - second.width) < 1);
      assert.ok(Math.abs(first.width + second.width - (container.width - 2)) < 1);
    }
    await page.keyboard.press("Tab");
    assert.equal(await online.evaluate((element) => element.matches(":focus-visible")), true);
    await page.keyboard.press("ArrowRight");
    assert.equal(await offline.isChecked(), true);
    assert.equal(await offline.evaluate((element) => element.matches(":focus-visible")), true);
    const beforeHover = await labels.nth(0).locator("span").evaluate((element) => getComputedStyle(element).backgroundColor);
    await labels.nth(0).hover();
    const afterHover = await labels.nth(0).locator("span").evaluate((element) => getComputedStyle(element).backgroundColor);
    assert.notEqual(afterHover, beforeHover);
    await online.evaluate((element) => { element.disabled = true; });
    assert.equal(await labels.nth(0).locator("span").evaluate((element) => getComputedStyle(element).cursor), "not-allowed");
  } finally {
    await browser.close();
  }
});
