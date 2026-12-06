"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const { chromium } = require("playwright");
const { createServer } = require("./server.cjs");

const ta = "33333333-3333-4333-8333-333333333333";
const room = "44444444-4444-4444-8444-444444444444";
const writes = new Set(["CreateCandidate", "UpdateCandidate", "RecordCall", "ProceedToScheduling",
  "RecordManualRound1Schedule", "MarkRound1Scheduled", "RecordPass", "RecordFail",
  "RequestReschedule", "CancelRound1"]);

async function observe(frame, id) {
  return frame.evaluate(async candidateId => {
    const list = await fetch("https://preview.invalid/api/data/v9.2/os_sr_cands?$filter=contains(os_sr_cand_cnum,'CAND-SYNTHETIC-24')");
    const read = async (entity, lookup) => (await Xrm.WebApi.retrieveMultipleRecords(entity,
      `?$filter=${lookup} eq ${candidateId}`)).entities;
    return {
      candidates: (await list.json()).value,
      candidate: await Xrm.WebApi.retrieveRecord("os_sr_cand", candidateId),
      calls: await read("os_sr_call", "_os_sr_call_cand_value"),
      history: await read("os_sr_csh", "_os_sr_csh_cand_value"),
      schedules: await read("os_sr_intv", "_os_sr_intv_cand_value"),
      dispatches: window.journeyWrites
    };
  }, id);
}

function counts(state, expected) {
  assert.deepEqual([state.candidates.length, state.calls.length, state.history.length,
    state.schedules.length, state.dispatches.length], expected);
}

test("synthetic browser journeys and uncertain manual scheduling stay isolated", { timeout: 180000 }, async t => {
  const server = createServer();
  await new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(0, "127.0.0.1", resolve);
  });
  let browser;
  try {
    const origin = `http://127.0.0.1:${server.address().port}`;
    browser = await chromium.launch({ executablePath: "/usr/bin/chromium", headless: true,
      args: ["--disable-background-networking", "--no-sandbox"] });
    for (const branch of ["pass", "fail", "cancel", "timeout", "lost-response"]) {
      await t.test(branch, async () => {
        const context = await browser.newContext({ serviceWorkers: "block" });
        const external = [], errors = [];
        await context.route("**/*", route => {
          if (new URL(route.request().url()).origin !== origin) {
            external.push(route.request().url());
            return route.abort();
          }
          return route.continue();
        });
        try {
          const page = await context.newPage();
          page.setDefaultTimeout(10000);
          page.on("pageerror", error => errors.push(error.message));
          page.on("dialog", dialog => dialog.accept());
          await page.goto(origin);
          const f = page.frameLocator("iframe");
          await f.locator("#candidate-rows tr.candidate-row").first().waitFor();
          const frame = page.frames().find(item => item.url().includes("candidate-console.html"));
          assert.ok(frame);
          await frame.evaluate(actions => {
            const original = window.fetch;
            window.journeyWrites = [];
            window.fetch = (input, options = {}) => {
              if (options.method === "POST") {
                const payload = JSON.parse(options.body);
                if (actions.includes(payload.ActionType)) window.journeyWrites.push(payload);
              }
              return original(input, options);
            };
          }, [...writes]);

          await f.locator("#open-create-candidate").click();
          await f.locator("#candidate-name").fill("Synthetic Journey Candidate");
          await f.locator("#candidate-email").fill("journey@example.invalid");
          await f.locator("#candidate-assigned-ta").selectOption(ta);
          await f.locator("#create-button").click();
          await f.locator("#notice").getByText(/created successfully/).waitFor();
          await f.locator("#candidate-rows tr.candidate-row").first().click();
          await f.locator("#edit-candidate-button").waitFor({ state: "visible" });
          const id = await frame.evaluate(() => document.querySelector("#candidate-rows tr.selected").dataset.candidateId);
          let state = await observe(frame, id);
          counts(state, [1, 0, 0, 0, 1]);
          assert.equal(state.candidates[0].os_sr_candid, id);

          await f.locator("#edit-candidate-button").click();
          await f.locator("#edit-candidate-name").fill("Synthetic Edited Journey");
          await f.locator("#save-candidate-profile").click();
          await f.locator("#notice").getByText(/profile updated/).waitFor();
          state = await observe(frame, id);
          counts(state, [1, 0, 0, 0, 2]);
          assert.equal(state.candidate.os_sr_cand_nm, "Synthetic Edited Journey");

          await f.locator("#call-outcome").selectOption("100010000");
          await f.locator("#call-notes").fill("Synthetic call note");
          await f.locator("#submit-call").click();
          await f.locator("#notice").getByText(/Waiting Manual Scheduling/).waitFor();
          await f.locator("#scheduling-panel").waitFor({ state: "visible" });
          state = await observe(frame, id);
          counts(state, [1, 1, 2, 0, 4]);
          assert.equal(state.candidate.os_sr_cand_stat, 100010002);
          assert.equal(state.calls[0].os_sr_call_nts, "Synthetic call note");

          await f.locator('label:has(#scheduling-interview-type-offline)').click();
          const date = new Date(Date.now() + 14 * 86400000).toISOString().slice(0, 10);
          await f.locator("#scheduling-date").fill(date);
          await f.locator("#scheduling-ta").selectOption(ta);
          await f.locator("#scheduling-location").selectOption(room);
          await f.locator("#scheduling-method").selectOption("manual");
          await f.locator("#scheduling-time").fill("09:10");
          await f.locator("#scheduling-end-time").fill("09:25");
          assert.equal(await f.locator("#scheduling-booking-confirm").isDisabled(), true);
          const uncertain = ["timeout", "lost-response"].includes(branch);
          if (uncertain) await f.locator("#preview-action-scenario").selectOption(branch);
          await f.locator("#save-schedule").click();
          if (uncertain) {
            await f.locator("#notice").getByText(/uncertain|could not be confirmed|may have been submitted/i).waitFor();
            state = await observe(frame, id);
            counts(state, branch === "timeout" ? [1, 1, 2, 0, 5] : [1, 1, 3, 1, 5]);
            assert.equal(state.candidate.os_sr_cand_stat, branch === "timeout" ? 100010002 : 100010003);
            assert.equal((await frame.evaluate(candidateId => window.previewFixture.snapshot(candidateId), id)).coreUncertain, true);
            await frame.evaluate(() => {
              document.getElementById("scheduling-form").dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
              document.getElementById("refresh-button").click();
            });
            await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
            assert.deepEqual(await observe(frame, id), state);
          } else {
            await f.locator("#notice").getByText(/Manual Scheduling.*availability not checked/).waitFor();
            state = await observe(frame, id);
            counts(state, [1, 1, 3, 1, 5]);
            assert.equal(state.candidate.os_sr_cand_stat, 100010003);
            assert.equal(state.schedules[0].os_sr_intv_strt, `${date}T02:10:00.000Z`);
            assert.equal(state.schedules[0].os_sr_intv_end, `${date}T02:25:00.000Z`);

            await f.locator("#reschedule-round1-button").click();
            await f.getByRole("heading", { name: "Reschedule Round 1" }).waitFor();
            assert.equal(await f.locator("#save-schedule").isDisabled(), true);
            assert.deepEqual(await observe(frame, id), state);

            if (branch === "cancel") {
              await f.locator("#cancel-round1-button").click();
              await f.locator("#cancellation-reason").fill("Synthetic cancellation");
              await f.locator("#confirm-cancellation").click();
              await f.locator("#notice").getByText(/schedule cancelled and preserved/).waitFor();
            } else {
              await f.locator("#record-interview-result-button").click();
              await f.locator("#interview-result-choice").selectOption(branch === "pass" ? "100000001" : "100000002");
              await f.locator("#save-interview-result").click();
              await f.locator("#notice").getByText(new RegExp(`result saved: ${branch}`, "i")).waitFor();
            }
            state = await observe(frame, id);
            counts(state, [1, 1, 4, 1, 6]);
            assert.equal(state.candidate.os_sr_cand_stat, branch === "cancel" ? 100010000 :
              branch === "pass" ? 100010004 : 100010005);
            if (branch === "cancel") {
              assert.equal(state.schedules[0].os_sr_intv_stat, 100000002);
              assert.equal(state.schedules[0].os_sr_intv_rsn, "Synthetic cancellation");
            } else assert.equal(state.schedules[0].os_sr_intv_res, branch === "pass" ? 100000001 : 100000002);
          }
          assert.deepEqual(state.dispatches.map(x => x.ActionType), ["CreateCandidate", "UpdateCandidate",
            "RecordCall", "ProceedToScheduling", "RecordManualRound1Schedule",
            ...(uncertain ? [] : [branch === "cancel" ? "CancelRound1" :
              branch === "pass" ? "RecordPass" : "RecordFail"])]);
          assert.equal(new Set(state.dispatches.map(x => x.CorrelationId)).size, state.dispatches.length);
          for (const request of state.dispatches) {
            assert.match(request.CorrelationId, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i);
            if (request.ActionType !== "CreateCandidate") assert.equal(request.CandidateId, id);
          }
          assert.deepEqual(state.history.map(x => [x.os_sr_csh_prevstat, x.os_sr_csh_newstat]),
            [[100010000, 100010001], [100010001, 100010002],
              ...(branch === "timeout" ? [] : [[100010002, 100010003]]),
              ...(uncertain ? [] : [[100010003, branch === "cancel" ? 100010000 :
                branch === "pass" ? 100010004 : 100010005]])]);
          assert.deepEqual(external, []);
          assert.deepEqual(errors, []);
        } finally {
          await context.close();
        }
      });
    }
  } finally {
    if (browser) await browser.close();
    await new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()));
  }
});
