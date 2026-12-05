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
        await page.frames()[1].evaluate(() => {
          const panel = document.getElementById("scheduling-panel");
          window.detachedSchedulingPanel = panel;
          window.detachedSchedulingNextSibling = panel.nextSibling;
          window.detachedSchedulingParent = panel.parentNode;
          panel.querySelector("#scheduling-time").value = "09:10";
          panel.remove();
          document.getElementById("refresh-button").click();
        });
        await page.waitForTimeout(300);
        assert.deepEqual(errors, [], "refresh must maintain detached scheduling controls without errors");
        assert.equal(await page.frames()[1].evaluate(() =>
          window.detachedSchedulingPanel.querySelector("#scheduling-time").value), "");
        await f.locator("#refresh-references").click();
        await f.locator("#notice").getByText("Active reference options refreshed.").waitFor();
        assert.ok(await page.frames()[1].evaluate(() =>
          window.detachedSchedulingPanel.querySelector("#scheduling-ta").options.length > 1));
        await page.frames()[1].evaluate(() => {
          window.detachedSchedulingParent.insertBefore(window.detachedSchedulingPanel, window.detachedSchedulingNextSibling);
          delete window.detachedSchedulingPanel;
          delete window.detachedSchedulingNextSibling;
          delete window.detachedSchedulingParent;
        });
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
        const detachedSubmission = await page.frames()[1].evaluate(() => {
          const panel = document.getElementById("scheduling-panel");
          const candidateId = document.querySelector("#candidate-rows tr.selected").dataset.candidateId;
          let dispatches = 0;
          const count = () => { dispatches++; };
          document.addEventListener("preview-core-dispatch", count);
          const before = window.previewFixture.snapshot(candidateId).schedules.length;
          window.detachedSchedulingPanel = panel;
          window.detachedSchedulingNextSibling = panel.nextSibling;
          window.detachedSchedulingParent = panel.parentNode;
          panel.remove();
          panel.querySelector("#scheduling-form").dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
          const after = window.previewFixture.snapshot(candidateId).schedules.length;
          document.removeEventListener("preview-core-dispatch", count);
          document.getElementById("refresh-button").click();
          return { dispatches, before, after };
        });
        assert.deepEqual(detachedSubmission, { dispatches: 0, before: 0, after: 0 });
        await f.locator("#schedule-round1-button").waitFor({ state: "visible" });
        assert.deepEqual(errors, [], "candidate refresh must maintain detached scheduling controls");
        await page.frames()[1].evaluate(() => {
          window.detachedSchedulingParent.insertBefore(window.detachedSchedulingPanel, window.detachedSchedulingNextSibling);
          delete window.detachedSchedulingPanel;
          delete window.detachedSchedulingNextSibling;
          delete window.detachedSchedulingParent;
        });
        await f.locator("#schedule-round1-button").click();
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
        await f.locator(".workspace-history summary").click();
        await f.locator("#status-history-rows").scrollIntoViewIfNeeded();
        assert.match(await f.locator("#call-history-rows").innerText(), /Synthetic call note/);
        assert.match(await f.locator("#status-history-rows").innerText(), /Round 1 Scheduled/);
        await shot("history");
        await f.locator("#record-interview-result-button").click();
        await f.locator("#interview-result-choice").selectOption("100000001");
        await f.locator("#save-interview-result").click();
        await f.locator("#notice").getByText(/result saved: Pass/).waitFor();
        await f.locator("#recruitment-progress").getByText(/Result — Current: Offer Extended/).waitFor();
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
        if (label === "desktop") {
          const frame = page.frames()[1];
          const installProbe = () => {
            const original = window.fetch;
            window.previewRequests = [];
            window.fetch = async (input, options) => {
              if (options?.method === "POST") window.previewRequests.push(JSON.parse(options.body));
              if (options?.method === "POST" && JSON.parse(options.body).ActionType === "CancelRound1" &&
                  window.previewCancellationGate) await window.previewCancellationGate;
              return original(input, options);
            };
            window.previewAction = async payload => {
              try {
                const response = await fetch("/api/data/v9.2/os_sr_cact", { method: "POST", body: JSON.stringify(payload) });
                return { status: response.status, body: await response.json() };
              } catch { return { status: "uncertain" }; }
            };
            window.previewRead = async id => ({
              candidate: await Xrm.WebApi.retrieveRecord("os_sr_cand", id),
              schedules: (await Xrm.WebApi.retrieveMultipleRecords("os_sr_intv", `?$filter=_os_sr_intv_cand_value eq ${id}`)).entities,
              history: (await Xrm.WebApi.retrieveMultipleRecords("os_sr_csh", `?$filter=_os_sr_csh_cand_value eq ${id}`)).entities
            });
          };
          await frame.evaluate(installProbe);
          const id = n => `${String(n).padStart(8, "0")}-aaaa-4aaa-8aaa-aaaaaaaaaaaa`;
          const start = new Date(Date.now() + 21 * 86400000);
          start.setUTCHours(3, 0, 0, 0);
          const end = new Date(start.getTime() + 30 * 60000);
          const schedule = { InterviewerId: "33333333-3333-4333-8333-333333333333",
            LocationId: "44444444-4444-4444-8444-444444444444", StartAt: start.toISOString(), EndAt: end.toISOString() };
          const send = payload => frame.evaluate(p => window.previewAction(p), payload);
          const read = candidate => frame.evaluate(candidateId => window.previewRead(candidateId), candidate);
          const action = (name, candidate, status, extra = {}) => ({ ActionType: name, CandidateId: candidate,
            ExpectedStatus: status, CorrelationId: crypto.randomUUID(), ...extra });
          for (const candidate of [id(1), id(2), id(3)]) {
            for (const payload of [
              action("RecordCall", candidate, 100010000, { CallOutcome: 100010000, ContactedAt: new Date().toISOString() }),
              action("ProceedToScheduling", candidate, 100010001),
              action("RecordManualRound1Schedule", candidate, 100010002, schedule)
            ]) assert.equal((await send(payload)).status, 200);
          }
          const initial = await read(id(1));
          assert.equal(initial.schedules.length, 1);
          const cancellation = action("CancelRound1", id(1), 100010003, { Reason: "Synthetic cancellation" });
          for (const [scenario, expected] of [["validation", 400], ["conflict", 400], ["denied", 403],
            ["busy", 503], ["stale", 400], ["unavailable", 503], ["unknown", 503], ["timeout", "uncertain"]]) {
            await f.locator("#preview-action-scenario").selectOption(scenario);
            const attempt = scenario === "timeout" ? { ...cancellation, CandidateId: id(4) } : cancellation;
            assert.equal((await send(attempt)).status, expected, scenario);
            assert.deepEqual(await read(id(1)), initial, `${scenario} must not mutate`);
          }
          await f.locator("#preview-action-scenario").selectOption("success");
          assert.equal((await send({ ...cancellation, Reason: "  " })).status, 400);
          assert.equal((await send({ ...cancellation, Unexpected: true })).status, 400);
          assert.deepEqual(await read(id(1)), initial);

          await f.locator("#candidate-search").fill("CAND-SYNTHETIC-01");
          await f.getByText("Page 1 of 1 (1 candidates)").waitFor();
          await f.locator("#candidate-rows tr.candidate-row").first().click();
          await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-01", { exact: true }).waitFor();
          await frame.evaluate(() => { window.previewRequests = []; });
          await f.locator("#cancel-round1-button").click();
          assert.equal(await f.locator("#confirm-cancellation").isEnabled(), true);
          await f.locator("#cancellation-reason").fill("Synthetic closed draft");
          await f.locator("#close-detail").click();
          assert.equal(await f.locator("#cancellation-panel").isHidden(), true);
          await f.locator("#candidate-rows tr.candidate-row").first().click();
          await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-01", { exact: true }).waitFor();
          await f.locator("#cancel-round1-button").click();
          assert.equal(await f.locator("#confirm-cancellation").isEnabled(), true);
          assert.equal(await f.locator("#cancellation-reason").inputValue(), "");
          assert.deepEqual(await frame.evaluate(() => window.previewRequests), []);
          await f.locator("#cancellation-reason").fill("Synthetic stale draft");
          await frame.evaluate(() => { window.previewRequests = []; });
          await f.locator("#close-detail").click();
          await f.locator("#candidate-search").fill("CAND-SYNTHETIC-03");
          await f.getByText("Page 1 of 1 (1 candidates)").waitFor();
          await f.locator("#candidate-rows tr.candidate-row").first().click();
          await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-03", { exact: true }).waitFor();
          assert.equal(await f.locator("#cancellation-panel").isHidden(), true);
          await f.locator("#cancel-round1-button").click();
          assert.equal(await f.locator("#confirm-cancellation").isEnabled(), true);
          assert.equal(await f.locator("#cancellation-reason").inputValue(), "");
          assert.deepEqual(await frame.evaluate(() => window.previewRequests), []);
          await f.locator("#reschedule-round1-button").click();
          await f.getByRole("heading", { name: "Reschedule Round 1" }).waitFor();
          assert.equal(await f.locator("#save-schedule").isDisabled(), true);
          await shot("reschedule-blocked");
          await f.locator("#close-detail").click();
          await f.locator("#candidate-search").fill("CAND-SYNTHETIC-04");
          await f.getByText("Page 1 of 1 (1 candidates)").waitFor();
          await f.locator("#candidate-rows tr.candidate-row").first().click();
          await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-04", { exact: true }).waitFor();
          assert.equal(await f.locator("#cancellation-panel").isHidden(), true);
          assert.equal(await f.locator("#confirm-cancellation").isDisabled(), true);
          assert.equal(await f.locator("#cancel-round1-button").isHidden(), true);
          await frame.evaluate(() => document.getElementById("cancel-round1-button").dispatchEvent(
            new MouseEvent("click", { bubbles: true })));
          await frame.evaluate(() => document.getElementById("cancellation-form").dispatchEvent(
            new Event("submit", { bubbles: true, cancelable: true })));
          assert.equal(await f.locator("#cancellation-panel").isHidden(), true);
          assert.equal(await f.locator("#confirm-cancellation").isDisabled(), true);
          assert.deepEqual(await frame.evaluate(() => window.previewRequests), []);
          await f.locator("#close-detail").click();
          await f.locator("#candidate-search").fill("CAND-SYNTHETIC-01");
          await f.getByText("Page 1 of 1 (1 candidates)").waitFor();
          await f.locator("#candidate-rows tr.candidate-row").first().click();
          await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-01", { exact: true }).waitFor();
          await f.locator("#cancel-round1-button").click();
          assert.equal(await f.locator("#confirm-cancellation").isEnabled(), true);
          assert.equal(await f.locator("#cancellation-reason").inputValue(), "");
          await f.locator("#cancellation-reason").fill("  Synthetic UI cancellation  ");
          await frame.evaluate(() => {
            window.previewRequests = [];
            window.previewCancellationGate = new Promise(resolve => { window.previewReleaseCancellation = resolve; });
          });
          await f.locator("#confirm-cancellation").click();
          assert.equal(await f.locator("#confirm-cancellation").isDisabled(), true);
          assert.equal(await f.locator("#cancel-round1-button").isDisabled(), true);
          assert.equal(await f.locator("#close-detail").isDisabled(), true);
          await frame.evaluate(() => {
            document.getElementById("cancel-round1-button").dispatchEvent(new MouseEvent("click", { bubbles: true }));
            document.getElementById("cancellation-form").dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
            document.querySelector("#candidate-rows tr.candidate-row").dispatchEvent(new MouseEvent("click", { bubbles: true }));
          });
          assert.equal(await f.locator("#cancellation-reason").inputValue(), "  Synthetic UI cancellation  ");
          assert.equal(await f.locator("#cancellation-panel").isVisible(), true);
          assert.equal((await frame.evaluate(() => window.previewRequests)).length, 1);
          await frame.evaluate(() => { window.previewReleaseCancellation(); window.previewCancellationGate = null; });
          await f.locator("#notice").getByText(/schedule cancelled and preserved/).waitFor();
          const uiCalls = await frame.evaluate(() => window.previewRequests);
          assert.equal(uiCalls.length, 1);
          assert.deepEqual(Object.keys(uiCalls[0]).sort(), ["ActionType", "CandidateId", "CorrelationId", "ExpectedStatus", "Reason"].sort());
          assert.deepEqual({ ...uiCalls[0], CorrelationId: "<guid>" }, { ActionType: "CancelRound1", CandidateId: id(1),
            ExpectedStatus: 100010003, Reason: "Synthetic UI cancellation", CorrelationId: "<guid>" });
          assert.match(uiCalls[0].CorrelationId, /^[0-9a-f-]{36}$/i);
          const cancelled = await read(id(1));
          assert.equal(cancelled.candidate.os_sr_cand_stat, 100010000);
          assert.equal(cancelled.schedules[0].os_sr_intv_stat, 100000002);
          assert.equal(cancelled.schedules[0].os_sr_intv_rsn, "Synthetic UI cancellation");
          assert.equal(cancelled.history.at(-1).os_sr_csh_cact, "CancelRound1");
          assert.equal((await send(uiCalls[0])).body.ResultCode, "DuplicateReplay");
          assert.deepEqual(await read(id(1)), cancelled);
          await shot("cancelled");

          const replacement = { ...schedule, InterviewerId: "55555555-5555-4555-8555-555555555555",
            LocationId: "66666666-6666-4666-8666-666666666666", Notes: "  Synthetic replacement  " };
          const reschedule = action("RequestReschedule", id(2), 100010003, { Reason: "  Synthetic reason  ", ...replacement });
          const applied = await send(reschedule);
          assert.equal(applied.status, 200);
          assert.equal(applied.body.CurrentStatus, 100010000);
          const changed = await read(id(2));
          assert.deepEqual(changed.schedules.map(s => s.os_sr_intv_stat), [100000003, 100000000]);
          assert.equal(changed.schedules[0].os_sr_intv_rsn, "Synthetic reason");
          assert.equal(changed.schedules[1].os_sr_intv_nts, "Synthetic replacement");
          assert.equal(changed.history.at(-1).os_sr_csh_rsn, "Synthetic reason");
          assert.equal((await send(reschedule)).body.ResultCode, "DuplicateReplay");
          assert.equal((await send({ ...reschedule, Reason: "Different reason" })).status, 400);
          assert.deepEqual(await read(id(2)), changed);
          assert.equal((await send(action("RecordCall", id(2), 100010000,
            { CallOutcome: 100010000, ContactedAt: new Date().toISOString() }))).status, 200);
          assert.equal((await send(action("ProceedToScheduling", id(2), 100010001))).status, 200);
          assert.equal((await send(action("RecordManualRound1Schedule", id(2), 100010002, replacement))).status, 200);
          const promoted = await read(id(2));
          assert.deepEqual(promoted.schedules.map(s => s.os_sr_intv_stat), [100000003, 100000001]);
          assert.equal(promoted.schedules[1].os_sr_intvid, changed.schedules[1].os_sr_intvid);

          await f.locator("#preview-reset").click();
          await f.getByText("Page 1 of 3 (23 candidates)").waitFor();
          await frame.evaluate(installProbe);
          for (const payload of [
            action("RecordCall", id(2), 100010000, { CallOutcome: 100010000, ContactedAt: new Date().toISOString() }),
            action("ProceedToScheduling", id(2), 100010001),
            action("RecordManualRound1Schedule", id(2), 100010002, schedule),
            action("RecordCall", id(3), 100010000, { CallOutcome: 100010000, ContactedAt: new Date().toISOString() }),
            action("ProceedToScheduling", id(3), 100010001),
            action("RecordManualRound1Schedule", id(3), 100010002, schedule)
          ]) assert.equal((await send(payload)).status, 200);
          await f.locator("#candidate-search").fill("CAND-SYNTHETIC-03");
          await f.getByText("Page 1 of 1 (1 candidates)").waitFor();
          await f.locator("#candidate-rows tr.candidate-row").first().click();
          await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-03", { exact: true }).waitFor();
          await f.locator("#cancel-round1-button").click();
          await f.locator("#cancellation-reason").fill("Synthetic other candidate draft");
          await frame.evaluate(() => { window.previewRequests = []; });
          await f.locator("#close-detail").click();
          await f.locator("#candidate-search").fill("CAND-SYNTHETIC-02");
          await f.getByText("Page 1 of 1 (1 candidates)").waitFor();
          await f.locator("#candidate-rows tr.candidate-row").getByText("CAND-SYNTHETIC-02").waitFor();
          await f.locator("#candidate-rows tr.candidate-row").first().click();
          await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-02", { exact: true }).waitFor();
          assert.equal(await f.locator("#cancellation-panel").isHidden(), true);
          await f.locator("#cancel-round1-button").click();
          assert.equal(await f.locator("#confirm-cancellation").isEnabled(), true);
          assert.equal(await f.locator("#cancellation-reason").inputValue(), "");
          assert.deepEqual(await frame.evaluate(() => window.previewRequests), []);
          await f.locator("#cancellation-reason").fill("Synthetic lost response");
          await f.locator("#preview-action-scenario").selectOption("lost-response");
          await frame.evaluate(() => { window.previewRequests = []; });
          await f.locator("#confirm-cancellation").click();
          await f.locator("#notice").getByText(/outcome is uncertain/).waitFor();
          await page.waitForTimeout(500);
          const lostRequests = await frame.evaluate(() => window.previewRequests);
          assert.equal(lostRequests.length, 1);
          const lost = lostRequests[0];
          assert.deepEqual({ ...lost, CorrelationId: "<guid>" }, { ActionType: "CancelRound1", CandidateId: id(2),
            ExpectedStatus: 100010003, Reason: "Synthetic lost response", CorrelationId: "<guid>" });
          await shot("lost-response");
          const lostState = await read(id(2));
          assert.equal(lostState.candidate.os_sr_cand_stat, 100010000);
          assert.equal(lostState.schedules[0].os_sr_intv_stat, 100000002);
          assert.equal(await f.locator("#cancellation-panel").isHidden(), true);
          assert.equal(await f.locator("#confirm-cancellation").isDisabled(), true);
          await frame.evaluate(() => {
            document.getElementById("cancel-round1-button").dispatchEvent(new MouseEvent("click", { bubbles: true }));
            document.getElementById("cancellation-form").dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
          });
          assert.equal((await frame.evaluate(() => window.previewRequests)).length, 1);
          await f.locator("#preview-action-scenario").selectOption("success");
          assert.equal((await send(lost)).status, 400);
          assert.deepEqual(await read(id(2)), lostState);
          const failed = await send(action("RecordFail", id(3), 100010003, { ResultNotes: "  Synthetic fail  " }));
          assert.equal(failed.status, 200);
          const failState = await read(id(3));
          assert.equal(failState.candidate.os_sr_cand_stat, 100010005);
          assert.equal(failState.schedules[0].os_sr_intv_res, 100000002);
          assert.equal(failState.schedules[0].os_sr_intv_rnts, "Synthetic fail");
          assert.equal(failState.history.at(-1).os_sr_csh_cact, "RecordFail");
          await f.locator("#preview-reset").click();
          await f.getByText("Page 1 of 3 (23 candidates)").waitFor();
          assert.equal(await f.locator("#preview-action-scenario").inputValue(), "success");
          assert.equal((await page.frames()[1].evaluate(candidateId => Xrm.WebApi.retrieveRecord("os_sr_cand", candidateId), id(1))).os_sr_cand_stat, 100010000);
          assert.equal((await page.frames()[1].evaluate(async candidateId => (await Xrm.WebApi.retrieveMultipleRecords("os_sr_intv", `?$filter=_os_sr_intv_cand_value eq ${candidateId}`)).entities, id(1))).length, 0);
        }
        assert.deepEqual(external, []);
        assert.deepEqual(errors, []);
      } finally { await context.close(); }
    }
  } finally {
    if (browser) await browser.close();
    child.kill("SIGTERM");
  }
});
