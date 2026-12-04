"use strict";
const { test } = require("node:test");
const assert = require("node:assert/strict");
const { spawn } = require("node:child_process");
const http = require("node:http");
const path = require("node:path");
const { chromium } = require("playwright");

const root = path.resolve(__dirname, "../..");
const artifacts = process.env.COPILOT_ARTIFACTS_DIR;

function request(port, route, options = {}) {
  return new Promise((resolve, reject) => {
    const req = http.request({ host: "127.0.0.1", port, path: route, ...options }, res => {
      res.resume(); res.on("end", () => resolve(res));
    });
    req.on("error", reject); req.end();
  });
}

test("launcher, isolation and actual Console lifecycle", { timeout: 120000 }, async () => {
  const child = spawn(process.execPath, ["tools/preview/server.cjs"], {
    cwd: root, env: { ...process.env, PREVIEW_PORT: "0" }, stdio: ["ignore", "pipe", "pipe"]
  });
  let browser;
  try {
    const port = await new Promise((resolve, reject) => {
      let output = "";
      child.stdout.on("data", data => {
        output += data;
        const match = output.match(/http:\/\/127\.0\.0\.1:(\d+)\//);
        if (match) resolve(Number(match[1]));
      });
      child.on("exit", code => reject(new Error(`launcher exited ${code}`)));
      child.on("error", reject);
    });
    const origin = `http://127.0.0.1:${port}`;
    assert.equal((await request(port, "/")).statusCode, 200);
    const direct = await request(port, "/os_/bso/candidate-console.html");
    assert.equal(direct.statusCode, 302);
    assert.equal(direct.headers.location, "/");
    assert.equal((await request(port, "/../AGENTS.md")).statusCode, 404);
    assert.equal((await request(port, "/%2e%2e/AGENTS.md")).statusCode, 404);
    assert.equal((await request(port, "/api/data/v9.2/os_sr_cact", { method: "POST", headers: { Origin: "https://evil.invalid" } })).statusCode, 403);
    assert.equal((await request(port, "/api/data/v9.2/os_sr_cact", { method: "POST", headers: { Origin: origin } })).statusCode, 403);
    assert.equal((await request(port, "/", { headers: { Host: "evil.invalid" } })).statusCode, 403);
    assert.match((await request(port, "/")).headers["content-security-policy"], /default-src 'none'.*connect-src 'self'.*frame-ancestors 'self'/);
    browser = await chromium.launch({ executablePath: "/usr/bin/chromium", headless: true,
      args: ["--disable-background-networking", "--no-sandbox"] });
    for (const [label, viewport] of [["desktop", { width: 1440, height: 1000 }], ["narrow", { width: 390, height: 844 }]]) {
      const context = await browser.newContext({ viewport, serviceWorkers: "block", reducedMotion: "reduce" });
      const external = [], errors = [], dialogs = [], messages = [];
      await context.route("**/*", route => {
        if (new URL(route.request().url()).origin !== origin) {
          external.push(route.request().url()); return route.abort();
        }
        return route.continue();
      });
      const page = await context.newPage();
      page.setDefaultTimeout(10000);
      page.on("pageerror", e => errors.push(e.message));
      page.on("dialog", dialog => { dialogs.push(dialog.message()); return dialog.accept(); });
      page.on("console", message => messages.push(message.text()));
      const shot = async name => {
        if (artifacts) await page.screenshot({ path: path.join(artifacts, `offline-preview-${label}-${name}.png`) });
      };
      try {
        await page.goto(`${origin}/os_/bso/candidate-console.html`);
        assert.equal(page.url(), `${origin}/`);
        assert.match(await page.locator("header").innerText(), /OFFLINE PREVIEW SYNTHETIC DATA/);
        const f = page.frameLocator("iframe");
        const rows = f.locator("#candidate-rows tr.candidate-row");
        await rows.first().waitFor();
        await f.getByText("Page 1 of 3 (23 candidates)").waitFor();
        await shot("list");
        await f.getByRole("button", { name: "Next", exact: true }).click();
        await f.getByText("Page 2 of 3 (23 candidates)").waitFor();
        await f.locator("#candidate-search").fill("Candidate 12");
        await f.getByText("Page 1 of 1 (1 candidates)").waitFor();
        await f.locator("#candidate-search").fill("");
        await f.getByText("Page 1 of 3 (23 candidates)").waitFor();
        await f.locator("#candidate-status-filter").selectOption("active");
        await f.getByText("Page 1 of 3 (22 candidates)").waitFor();
        await f.locator("#candidate-status-filter").selectOption("");
        await f.locator("#open-create-candidate").click();
        await shot("create");
        await f.locator("#candidate-name").fill("Synthetic New Candidate");
        await f.locator("#candidate-email").fill("not-an-email");
        await f.locator("#create-button").click();
        await f.locator("#candidate-email-error").getByText("Enter a valid email address.").waitFor();
        await shot("error-validation");
        await f.locator("#candidate-email").fill("new@example.invalid");
        await f.locator("#candidate-name").fill("Not synthetic");
        await f.locator("#create-button").click();
        assert.match(dialogs.pop(), /use a name beginning Synthetic/);
        await f.locator("#candidate-name").fill("Synthetic New Candidate");
        await f.locator("#candidate-cv-url").fill("https://example.invalid/cv");
        await f.locator("#candidate-assigned-ta").selectOption("33333333-3333-4333-8333-333333333333");
        await f.locator("#create-button").click();
        await f.locator("#notice").getByText(/created successfully/).waitFor().catch(async e => {
          await shot("debug-create");
          const state = await f.locator("#candidate-form").evaluate(el => ({
            valid: el.checkValidity(), disabled: el.querySelector("#create-button").disabled,
            values: [...el.querySelectorAll("input")].map(x => [x.id, x.value, x.validationMessage])
          }));
          throw new Error(`${e.message}; notice=${await f.locator("#notice").innerText()}; state=${JSON.stringify(state)}; errors=${errors.join(",")}; dialogs=${dialogs}; console=${messages}`);
        });
        await shot("success-create");
        await rows.first().click();
        await f.locator("#detail-panel").waitFor({ state: "visible" });
        await f.locator("#edit-candidate-button").waitFor({ state: "visible" });
        await shot("detail");
        const pagesBefore = context.pages().length;
        await f.getByRole("link", { name: "https://example.invalid/cv" }).click();
        assert.equal(context.pages().length, pagesBefore);
        assert.equal(await page.frames()[1].evaluate(() => window.open("https://example.invalid/")), null);
        await f.locator("#edit-candidate-button").click();
        await shot("edit");
        await f.locator("#edit-candidate-name").fill("Synthetic Edited Candidate");
        await f.locator("#save-candidate-profile").click();
        await f.locator("#notice").getByText(/profile updated/).waitFor();
        await f.locator("#call-entry-panel").scrollIntoViewIfNeeded();
        await shot("call");
        await f.locator("#call-outcome").selectOption("100010000");
        await f.locator("#call-notes").fill("Synthetic call note");
        await f.locator("#submit-call").click();
        await f.locator("#notice").getByText(/Waiting Manual Scheduling/).waitFor();
        await f.locator("#scheduling-panel").waitFor({ state: "visible" });
        await f.locator("#scheduling-panel").scrollIntoViewIfNeeded();
        await shot("scheduling");
        await f.locator('label:has(#scheduling-interview-type-offline)').click();
        const date = new Date(Date.now() + 14 * 86400000);
        while ([0, 6].includes(date.getUTCDay())) date.setUTCDate(date.getUTCDate() + 1);
        await f.locator("#scheduling-date").fill(date.toISOString().slice(0, 10));
        await f.locator("#scheduling-ta").selectOption("33333333-3333-4333-8333-333333333333");
        await f.locator("#scheduling-location").selectOption("44444444-4444-4444-8444-444444444444");
        await f.locator("#scheduling-method").selectOption("manual");
        await f.locator("#scheduling-time").fill("09:10");
        await f.locator("#scheduling-end-time").fill("09:25");
        assert.equal(await f.locator("#scheduling-booking-confirm").isDisabled(), true);
        await f.locator("#save-schedule").click();
        await f.locator("#notice").getByText(/Manual Scheduling.*availability not checked/).waitFor();
        await f.locator("#notice").scrollIntoViewIfNeeded();
        await shot("success-schedule");
        await f.locator("#status-history-rows").scrollIntoViewIfNeeded();
        assert.match(await f.locator("#call-history-rows").innerText(), /Synthetic call note/);
        assert.match(await f.locator("#status-history-rows").innerText(), /Round 1 Scheduled/);
        await shot("history");
        await f.locator("#record-interview-result-button").click();
        await f.locator("#interview-result-choice").selectOption("100000001");
        await f.locator("#save-interview-result").click();
        await f.locator("#notice").getByText(/result saved: Pass/).waitFor();
        await f.locator("#notice").scrollIntoViewIfNeeded();
        await shot("success-result");
        // A server-side invalid transition/booking is rejected, not forwarded.
        const rejection = await page.frames()[1].evaluate(async () => {
          const response = await fetch("/api/data/v9.2/os_sr_cact", { method: "POST", body: JSON.stringify({
            ActionType: "MarkRound1Scheduled", CandidateId: "00000001-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
            ExpectedStatus: 100010000, CorrelationId: crypto.randomUUID()
          }) }); return response.status;
        });
        assert.equal(rejection, 400);
        await page.reload();
        await f.getByText("Page 1 of 3 (23 candidates)").waitFor();
        assert.equal(await rows.count(), 10);
        assert.deepEqual(external, []);
        assert.deepEqual(errors, []);
      } finally { await context.close(); }
    }
  } finally {
    if (browser) await browser.close();
    child.kill("SIGTERM");
  }
});
