"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const { spawn } = require("node:child_process");
const { EventEmitter } = require("node:events");
const path = require("node:path");
const { chromium } = require("playwright");

const root = path.resolve(__dirname, "../..");
const candidateId = "00000001-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const taId = "33333333-3333-4333-8333-333333333333";
const roomId = "44444444-4444-4444-8444-444444444444";
const writes = ["CreateCandidate", "UpdateCandidate", "RecordCall", "ProceedToScheduling",
  "RecordManualRound1Schedule"];

function waitForServer(child, timeoutMs = 10000) {
  return new Promise((resolve, reject) => {
    let output = "", stderr = "";
    const cleanup = () => {
      clearTimeout(timer);
      child.stdout.removeListener("data", onOutput);
      child.stderr.removeListener("data", onStderr);
      child.removeListener("error", onError);
      child.removeListener("exit", onExit);
    };
    const onOutput = data => {
      output = (output + data).slice(-8192);
      const match = output.match(/http:\/\/127\.0\.0\.1:(\d+)\//);
      if (match) {
        cleanup();
        resolve(Number(match[1]));
      }
    };
    const onStderr = data => { stderr = (stderr + data).slice(-8192); };
    const onError = error => { cleanup(); reject(error); };
    const onExit = (code, signal) => {
      cleanup();
      reject(new Error(`preview launcher exited ${code ?? signal}${stderr ? `: ${stderr}` : ""}`));
    };
    const timer = setTimeout(() => {
      cleanup();
      reject(new Error(`preview launcher did not start within ${timeoutMs}ms${stderr ? `: ${stderr}` : ""}`));
    }, timeoutMs);
    child.stdout.on("data", onOutput);
    child.stderr.on("data", onStderr);
    child.once("error", onError);
    child.once("exit", onExit);
  });
}

async function seed(frame, action, status, extra = {}) {
  const result = await frame.evaluate(async payload => {
    const response = await fetch("/api/data/v9.2/os_sr_cact", {
      method: "POST", body: JSON.stringify(payload)
    });
    return { status: response.status, body: await response.json() };
  }, { ActionType: action, CandidateId: candidateId, ExpectedStatus: status,
    CorrelationId: crypto.randomUUID(), ...extra });
  assert.equal(result.status, 200);
  assert.equal(result.body.ResultCode, "Applied");
}

async function readState(frame) {
  return frame.evaluate(async id => ({
    candidate: await Xrm.WebApi.retrieveRecord("os_sr_cand", id),
    calls: (await Xrm.WebApi.retrieveMultipleRecords("os_sr_call", `?$filter=_os_sr_call_cand_value eq ${id}`)).entities,
    history: (await Xrm.WebApi.retrieveMultipleRecords("os_sr_csh", `?$filter=_os_sr_csh_cand_value eq ${id}`)).entities,
    schedules: (await Xrm.WebApi.retrieveMultipleRecords("os_sr_intv", `?$filter=_os_sr_intv_cand_value eq ${id}`)).entities
  }), candidateId);
}

async function readCreated(frame) {
  return frame.evaluate(async () => {
    const response = await fetch("https://preview.invalid/api/data/v9.2/os_sr_cands?$filter=contains(os_sr_cand_cnum,'CAND-SYNTHETIC-24')");
    return (await response.json()).value;
  });
}

test("Core write timeout and lost response are not automatically retried", { timeout: 240000 }, async t => {
  const child = spawn(process.execPath, ["tools/preview/server.cjs"], {
    cwd: root, env: { ...process.env, PREVIEW_PORT: "0" }, stdio: ["ignore", "pipe", "pipe"]
  });
  let browser;
  try {
    const port = await waitForServer(child);
    const origin = `http://127.0.0.1:${port}`;
    browser = await chromium.launch({ executablePath: "/usr/bin/chromium", headless: true,
      args: ["--disable-background-networking", "--no-sandbox"] });
    for (const action of writes) for (const scenario of ["timeout", "lost-response"]) {
      await t.test(`${action}: ${scenario}`, async () => {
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

          if (["ProceedToScheduling", "RecordManualRound1Schedule"].includes(action)) {
            await seed(frame, "RecordCall", 100010000, {
              CallOutcome: 100010000, ContactedAt: new Date().toISOString()
            });
          }
          if (action === "RecordManualRound1Schedule") {
            await seed(frame, "ProceedToScheduling", 100010001);
          }
          const before = await readState(frame);
          assert.equal((await readCreated(frame)).length, 0);

          if (action === "CreateCandidate") {
            await f.locator("#open-create-candidate").click();
            await f.locator("#candidate-name").fill("Synthetic Ambiguous Create");
            await f.locator("#candidate-email").fill("ambiguous@example.invalid");
          } else {
            await f.locator("#candidate-search").fill("CAND-SYNTHETIC-01");
            await f.getByText("Page 1 of 1 (1 candidates)").waitFor();
            await f.locator("#candidate-rows tr.candidate-row").first().click();
            await f.locator("#candidate-details").getByText("CAND-SYNTHETIC-01", { exact: true }).waitFor();
          }

          let expected;
          let submit;
          if (action === "CreateCandidate") {
            expected = { ActionType: action, CandidateName: "Synthetic Ambiguous Create",
              CandidateEmail: "ambiguous@example.invalid" };
            submit = "#create-button";
          } else if (action === "UpdateCandidate") {
            await f.locator("#edit-candidate-button").click();
            await f.locator("#edit-candidate-name").fill("Synthetic Updated Candidate");
            expected = { ActionType: action, CandidateId: candidateId, ExpectedStatus: 100010000,
              CandidateName: "Synthetic Updated Candidate", ProfileFieldMask: "CandidateName" };
            submit = "#save-candidate-profile";
          } else if (action === "RecordCall") {
            await f.locator("#call-outcome").selectOption("100010001");
            await f.locator("#call-notes").fill("Synthetic no-answer note");
            expected = { ActionType: action, CandidateId: candidateId, ExpectedStatus: 100010000,
              CallOutcome: 100010001, ContactedAt: "<time>", Notes: "Synthetic no-answer note" };
            submit = "#submit-call";
          } else if (action === "ProceedToScheduling") {
            expected = { ActionType: action, CandidateId: candidateId, ExpectedStatus: 100010001 };
            submit = "#waiting-status-button";
          } else {
            await f.locator("#schedule-round1-button").click();
            await f.locator('label:has(#scheduling-interview-type-offline)').click();
            const date = new Date(Date.now() + 14 * 86400000).toISOString().slice(0, 10);
            await f.locator("#scheduling-date").fill(date);
            await f.locator("#scheduling-ta").selectOption(taId);
            await f.locator("#scheduling-location").selectOption(roomId);
            await f.locator("#scheduling-method").selectOption("manual");
            await f.locator("#scheduling-time").fill("09:10");
            await f.locator("#scheduling-end-time").fill("09:25");
            await f.locator("#scheduling-notes").fill("Synthetic manual notes");
            expected = { ActionType: action, CandidateId: candidateId, ExpectedStatus: 100010002,
              InterviewerId: taId, LocationId: roomId, StartAt: `${date}T02:10:00.000Z`,
              EndAt: `${date}T02:25:00.000Z`, Notes: "Synthetic manual notes" };
            submit = "#save-schedule";
          }

          await f.locator("#preview-action-scenario").selectOption(scenario);
          await frame.evaluate(() => {
            const original = window.fetch;
            window.observedCoreWrites = [];
            window.fetch = (input, options = {}) => {
              if (options.method === "POST") {
                const payload = JSON.parse(options.body);
                if (["CreateCandidate", "UpdateCandidate", "RecordCall", "ProceedToScheduling",
                  "RecordManualRound1Schedule", "MarkRound1Scheduled", "RequestReschedule",
                  "CancelRound1", "RecordPass", "RecordFail"].includes(payload.ActionType)) {
                  window.observedCoreWrites.push(payload);
                }
              }
              return original(input, options);
            };
          });
          await f.locator(submit).click();
          await f.locator("#notice").getByText(/uncertain|could not be confirmed|may have been submitted/i).waitFor();
          await f.locator('#candidate-form[aria-busy="false"]').waitFor({ state: "attached" });
          const requests = await frame.evaluate(() => window.observedCoreWrites);
          assert.equal(requests.length, 1, "exactly one Core write through failure reconciliation");
          const { CorrelationId, ...payload } = requests[0];
          assert.match(CorrelationId, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i);
          if (action === "RecordCall") {
            assert.ok(Number.isFinite(Date.parse(payload.ContactedAt)));
            payload.ContactedAt = "<time>";
          }
          assert.deepEqual(payload, expected);

          const after = await readState(frame);
          if (action === "RecordManualRound1Schedule") {
            await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
            await f.locator("#preview-composition").selectOption("synthetic");
            assert.equal(await f.locator("#preview-composition").inputValue(), "native");
            await frame.evaluate(() => document.getElementById("refresh-button").click());
            await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
            await f.locator("#preview-composition").selectOption("synthetic");
            assert.equal(await f.locator("#preview-composition").inputValue(), "native");
            assert.equal((await frame.evaluate(() => window.observedCoreWrites)).length, 1);
            assert.deepEqual(await readState(frame), after);
          }
          const committed = scenario === "lost-response";
          const created = await readCreated(frame);
          assert.equal(created.length, action === "CreateCandidate" && committed ? 1 : 0);
          if (created.length) {
            assert.equal(created[0].os_sr_cand_nm, expected.CandidateName);
            assert.equal(created[0].os_sr_cand_eml, expected.CandidateEmail);
            assert.equal(created[0].os_sr_cand_stat, 100010000);
          }
          assert.equal(after.calls.length, before.calls.length + (action === "RecordCall" && committed ? 1 : 0));
          assert.equal(after.history.length, before.history.length +
            (committed && ["ProceedToScheduling", "RecordManualRound1Schedule"].includes(action) ? 1 : 0));
          assert.equal(after.schedules.length, before.schedules.length +
            (action === "RecordManualRound1Schedule" && committed ? 1 : 0));
          assert.equal(after.candidate.os_sr_cand_nm,
            action === "UpdateCandidate" && committed ? "Synthetic Updated Candidate" : before.candidate.os_sr_cand_nm);
          assert.equal(after.candidate.os_sr_cand_stat, committed && action === "ProceedToScheduling" ? 100010002 :
            committed && action === "RecordManualRound1Schedule" ? 100010003 : before.candidate.os_sr_cand_stat);
          if (committed && action === "RecordCall") {
            const call = after.calls.at(-1);
            assert.equal(call.os_sr_call_corid, CorrelationId);
            assert.equal(call.os_sr_call_out, expected.CallOutcome);
            assert.equal(call.os_sr_call_nts, expected.Notes);
            assert.equal(call.os_sr_call_ctat, requests[0].ContactedAt);
          }
          if (committed && ["ProceedToScheduling", "RecordManualRound1Schedule"].includes(action)) {
            const history = after.history.at(-1);
            assert.equal(history.os_sr_csh_cact, action);
            assert.equal(history.os_sr_csh_corid, CorrelationId);
            assert.equal(history.os_sr_csh_prevstat, expected.ExpectedStatus);
            assert.equal(history.os_sr_csh_newstat, after.candidate.os_sr_cand_stat);
          }
          if (committed && action === "RecordManualRound1Schedule") {
            const schedule = after.schedules.at(-1);
            assert.equal(schedule._os_sr_intv_ta_value, expected.InterviewerId);
            assert.equal(schedule._os_sr_intv_loc_value, expected.LocationId);
            assert.equal(schedule.os_sr_intv_strt, expected.StartAt);
            assert.equal(schedule.os_sr_intv_end, expected.EndAt);
            assert.equal(schedule.os_sr_intv_nts, expected.Notes);
          }
          assert.equal((await frame.evaluate(() => window.observedCoreWrites)).length, 1,
            "no additional Core write through state readback");
          assert.deepEqual(external, []);
          assert.deepEqual(errors, []);
        } finally {
          await context.close();
        }
      });
    }
  } finally {
    try {
      if (browser) await browser.close();
    } finally {
      child.kill("SIGTERM");
    }
  }
});

test("preview startup barrier handles output, exit and timeout", async () => {
  const fakeChild = () => Object.assign(new EventEmitter(), {
    stdout: new EventEmitter(), stderr: new EventEmitter()
  });
  const ready = fakeChild();
  const listening = waitForServer(ready, 1000);
  ready.stdout.emit("data", "Listening on http://127.0.");
  ready.stdout.emit("data", "0.1:12345/\n");
  assert.equal(await listening, 12345);
  assert.equal(ready.stdout.listenerCount("data"), 0);
  assert.equal(ready.listenerCount("exit"), 0);

  const exited = fakeChild();
  const failure = waitForServer(exited, 1000);
  exited.stderr.emit("data", "synthetic startup error");
  exited.emit("exit", 1, null);
  await assert.rejects(failure, /exited 1: synthetic startup error/);
  assert.equal(exited.stderr.listenerCount("data"), 0);

  const errored = fakeChild();
  const spawnFailure = waitForServer(errored, 1000);
  errored.emit("error", new Error("synthetic spawn error"));
  await assert.rejects(spawnFailure, /synthetic spawn error/);
  assert.equal(errored.stdout.listenerCount("data"), 0);

  const stalled = fakeChild();
  await assert.rejects(waitForServer(stalled, 20), /did not start within 20ms/);
  assert.equal(stalled.listenerCount("error"), 0);
  assert.equal(stalled.stdout.listenerCount("data"), 0);
});

test("preview startup barrier reaches the local launcher", { timeout: 15000 }, async () => {
  const child = spawn(process.execPath, ["tools/preview/server.cjs"], {
    cwd: root, env: { ...process.env, PREVIEW_PORT: "0" }, stdio: ["ignore", "pipe", "pipe"]
  });
  try {
    const port = await waitForServer(child);
    const response = await fetch(`http://127.0.0.1:${port}/`);
    assert.equal(response.status, 200);
    await response.body.cancel();
  } finally {
    child.kill("SIGTERM");
  }
});
