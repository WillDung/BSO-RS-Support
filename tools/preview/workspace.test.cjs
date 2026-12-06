"use strict";
const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const { webcrypto } = require("node:crypto");
const { spawn } = require("node:child_process");
const path = require("node:path");
const { chromium } = require("playwright");

function fixture(storage = new Map()) {
  const listeners = {}, nodes = {};
  const document = { head: { appendChild() {} }, createElement: () => ({
    appendChild() {}, append() {}, setAttribute() {}, addEventListener(name, callback) { this[name] = callback; },
    set id(value) { nodes[value] = this; }
  }), addEventListener(name, callback) { listeners[name] = callback; },
    dispatchEvent() {}, querySelector: () => null };
  const sessionStorage = { getItem: key => storage.get(key) || null,
    setItem: (key, value) => storage.set(key, value) };
  const context = { window: {}, document, crypto: webcrypto, URL, URLSearchParams, Response, Date, Map,
    sessionStorage, CustomEvent: class {}, location: { origin: "http://127.0.0.1:4178", href: "http://127.0.0.1:4178/" } };
  vm.runInNewContext(fs.readFileSync(require.resolve("./fixture.js"), "utf8"), context);
  listeners.DOMContentLoaded();
  context.window.setScenario = value => { nodes["preview-action-scenario"].value = value; nodes["preview-action-scenario"].change(); };
  return context.window;
}
const candidate = n => `${String(n).padStart(8, "0")}-aaaa-4aaa-8aaa-aaaaaaaaaaaa`;
const ta = "33333333-3333-4333-8333-333333333333";
const room = "44444444-4444-4444-8444-444444444444";
const correlation = () => webcrypto.randomUUID();
const date = () => new Date(Date.now() + 14 * 86400000).toISOString().slice(0, 10);
const input = () => ({ mode: "online", taId: ta, roomId: null, date: date(), duration: 30, scenario: "free" });
async function action(win, p) {
  const response = await win.fetch("/api/data/v9.2/os_sr_cact", { method: "POST",
    body: JSON.stringify({ CorrelationId: correlation(), ...p }) });
  assert.equal(response.status, 200);
  return response.json();
}
async function waiting(win, id) {
  await action(win, { ActionType: "RecordCall", CandidateId: id, ExpectedStatus: 100010000,
    CallOutcome: 100010000, ContactedAt: new Date().toISOString() });
  await action(win, { ActionType: "ProceedToScheduling", CandidateId: id, ExpectedStatus: 100010001 });
}

test("synthetic eligibility is candidate, version, resource and duration bound", async () => {
  const win = fixture(), api = win.previewFixture, first = candidate(1), second = candidate(2);
  await waiting(win, first); await waiting(win, second);
  let selected = api.availability(first, input()).slots[0];
  assert.throws(() => api.book(second, selected.token, correlation(), null), /STALE/);
  const id = correlation(), booked = api.book(first, selected.token, id, null);
  assert.equal(api.book(first, selected.token, id, null).duplicate, true);
  assert.throws(() => api.book(first, selected.token, id, null, "different"), /CONFLICT/);
  const snapshot = api.snapshot(first);
  assert.equal(snapshot.candidate.os_sr_cand_stat, 100010003);
  assert.equal(snapshot.schedules[0].os_sr_intvid, booked.scheduleId);
  assert.equal(snapshot.histories.at(-1).os_sr_cshid, booked.historyId);
  assert.equal(snapshot.receipts.at(-1).correlation, id);
  const shared = await win.Xrm.WebApi.retrieveMultipleRecords("os_sr_intv",
    `?$filter=_os_sr_intv_cand_value eq ${first}`);
  assert.equal(shared.entities[0].os_sr_intvid, booked.scheduleId);
  assert.equal(api.availability(second, input()).slots[0].status, "busy");
  assert.equal(api.availability(second, { ...input(), scenario: "unknown" }).slots[2].status, "unknown");
  assert.equal(api.availability(second, { ...input(), scenario: "room-busy" }).slots[2].status, "free");
  assert.equal(api.availability(second, { ...input(), mode: "offline", roomId: room, scenario: "room-busy" }).slots[2].status, "busy");
  assert.equal(api.availability(second, { ...input(), duration: 60 }).slots[31].status, "unknown");
  assert.throws(() => api.availability(first, { ...input(), date: "2026-02-31" }), /INVALID/);
  selected = api.availability(first, input()).slots[4];
  assert.throws(() => api.book(first, selected.token, correlation(), "wrong", "Synthetic reason"), /STALE/);
  assert.throws(() => api.book(first, selected.token, correlation(), booked.scheduleId), /INVALID_STATE/);
  const moved = api.book(first, selected.token, correlation(), booked.scheduleId, "Synthetic reason");
  const after = api.snapshot(first);
  assert.equal(after.candidate.os_sr_cand_stat, 100010000);
  assert.equal(after.schedules.find(row => row.os_sr_intvid === booked.scheduleId).os_sr_intv_stat, 100000003);
  assert.equal(after.schedules.find(row => row.os_sr_intvid === moved.scheduleId).os_sr_intv_stat, 100000000);
  assert.equal(after.histories.at(-1).os_sr_csh_rsn, "Synthetic reason");
  assert.throws(() => api.book(second, selected.token, correlation(), null), /STALE/);
});

test("a core action invalidates previously issued synthetic eligibility", async () => {
  const win = fixture(), api = win.previewFixture, first = candidate(1);
  await waiting(win, first);
  const token = api.availability(first, input()).slots[0].token;
  await action(win, { ActionType: "UpdateCandidate", CandidateId: first, ExpectedStatus: 100010002,
    CandidateName: "Synthetic Updated", ProfileFieldMask: "CandidateName" });
  assert.throws(() => api.book(first, token, correlation(), null), /STALE/);
  assert.equal(api.snapshot(first).schedules.length, 0);
});

test("uncertain Candidate Core dispatch blocks synthetic booking independently of status", async () => {
  const win = fixture(), api = win.previewFixture, first = candidate(1), other = candidate(2);
  await waiting(win, first);
  const token = api.availability(first, input()).slots[0].token;
  win.setScenario("timeout");
  await assert.rejects(() => action(win, { ActionType: "RecordManualRound1Schedule",
    CandidateId: first, ExpectedStatus: 100010002 }), /OFFLINE_PREVIEW_TIMEOUT/);
  assert.equal(api.snapshot(first).coreUncertain, true);
  assert.equal(api.snapshot(other).coreUncertain, false);
  assert.throws(() => api.book(first, token, correlation(), null), /STALE/);
});

test("preview uncertainty blocks Core and preview writes across fixture reload", async () => {
  for (const scenario of ["timeout", "lost-response"]) {
    const storage = new Map(), win = fixture(storage), api = win.previewFixture, first = candidate(1), other = candidate(2);
    await waiting(win, first);
    const token = api.availability(first, input()).slots[0].token;
    const operation = correlation();
    win.setScenario(scenario);
    assert.throws(() => api.book(first, token, operation, null), /UNCERTAIN/);
    win.setScenario("success");
    const response = await win.fetch("/api/data/v9.2/os_sr_cact", { method: "POST",
      body: JSON.stringify({ ActionType: "RecordManualRound1Schedule", CandidateId: first,
        ExpectedStatus: 100010002, CorrelationId: correlation(), InterviewerId: ta, LocationId: room,
        StartAt: new Date(Date.now() + 14 * 86400000).toISOString(),
        EndAt: new Date(Date.now() + 14 * 86400000 + 1800000).toISOString() }) });
    assert.equal(response.status, 400);
    if (scenario === "lost-response") {
      const pass = await win.fetch("/api/data/v9.2/os_sr_cact", { method: "POST",
        body: JSON.stringify({ ActionType: "RecordPass", CandidateId: first,
          ExpectedStatus: 100010003, CorrelationId: correlation() }) });
      assert.equal(pass.status, 400);
      assert.equal(api.snapshot(first).schedules[0].os_sr_intv_res, 100000000);
    }
    assert.throws(() => api.book(first, token, operation, null), /STALE/);
    await action(win, { ActionType: "RecordCall", CandidateId: other, ExpectedStatus: 100010000,
      CallOutcome: 100010001, ContactedAt: new Date().toISOString() });
    const reloaded = fixture(storage);
    assert.equal(reloaded.previewFixture.snapshot(first).coreUncertain, true);
    const retry = await reloaded.fetch("/api/data/v9.2/os_sr_cact", { method: "POST",
      body: JSON.stringify({ ActionType: "RecordCall", CandidateId: first, ExpectedStatus: 100010000,
        CallOutcome: 100010000, ContactedAt: new Date().toISOString(), CorrelationId: correlation() }) });
    assert.equal(retry.status, 400);
    assert.equal(reloaded.previewFixture.snapshot(other).coreUncertain, false);
  }
});

test("lost Core response blocks preview and other Core writes, including after reload", async () => {
  const storage = new Map(), win = fixture(storage), api = win.previewFixture, first = candidate(1);
  await waiting(win, first);
  const token = api.availability(first, input()).slots[0].token;
  win.setScenario("lost-response");
  await assert.rejects(() => action(win, { ActionType: "RecordManualRound1Schedule",
    CandidateId: first, ExpectedStatus: 100010002, InterviewerId: ta, LocationId: room,
    StartAt: `${date()}T02:00:00Z`, EndAt: `${date()}T02:30:00Z` }), /OFFLINE_PREVIEW_RESPONSE_LOST/);
  assert.equal(api.snapshot(first).candidate.os_sr_cand_stat, 100010003);
  win.setScenario("success");
  assert.throws(() => api.book(first, token, correlation(), null), /STALE/);
  const pass = await win.fetch("/api/data/v9.2/os_sr_cact", { method: "POST",
    body: JSON.stringify({ ActionType: "RecordPass", CandidateId: first,
      ExpectedStatus: 100010003, CorrelationId: correlation() }) });
  assert.equal(pass.status, 400);
  assert.equal(fixture(storage).previewFixture.snapshot(first).coreUncertain, true);
});

test("legacy Core uncertainty locks remain effective across reload", async () => {
  const storage = new Map([["offline-preview-core-uncertain-candidates", JSON.stringify([candidate(1)])]]);
  const win = fixture(storage);
  assert.equal(win.previewFixture.snapshot(candidate(1)).coreUncertain, true);
  const response = await win.fetch("/api/data/v9.2/os_sr_cact", { method: "POST",
    body: JSON.stringify({ ActionType: "RecordCall", CandidateId: candidate(1), ExpectedStatus: 100010000,
      CallOutcome: 100010000, ContactedAt: new Date().toISOString(), CorrelationId: correlation() }) });
  assert.equal(response.status, 400);
});

test("unknown CreateCandidate outcomes block create retries and lock a lost-response candidate", async () => {
  for (const scenario of ["timeout", "lost-response"]) {
    const storage = new Map(), win = fixture(storage), first = candidate(1), operation = correlation();
    const create = { ActionType: "CreateCandidate", CandidateName: "Synthetic Created",
      CandidateEmail: "created@example.invalid", CorrelationId: operation };
    const send = (target, payload) => target.fetch("/api/data/v9.2/os_sr_cact",
      { method: "POST", body: JSON.stringify(payload) });
    win.setScenario(scenario);
    await assert.rejects(() => send(win, create), /OFFLINE_PREVIEW_(TIMEOUT|RESPONSE_LOST)/);
    assert.equal(storage.get("offline-preview-uncertain-create"), "pending");
    const rows = await (await win.fetch("https://preview.invalid/api/data/v9.2/os_sr_cands")).json();
    const created = rows.value.find(row => row.os_sr_cand_nm === "Synthetic Created");
    if (scenario === "lost-response") {
      assert.ok(created);
      assert.equal(win.previewFixture.snapshot(created.os_sr_candid).coreUncertain, true);
      const call = await send(win, { ActionType: "RecordCall", CandidateId: created.os_sr_candid,
        ExpectedStatus: 100010000, CallOutcome: 100010000, ContactedAt: new Date().toISOString(),
        CorrelationId: correlation() });
      assert.equal(call.status, 400);
      assert.ok(JSON.parse(storage.get("offline-preview-uncertain-candidates")).includes(created.os_sr_candid));
    } else assert.equal(created, undefined);
    win.setScenario("success");
    assert.equal((await send(win, create)).status, 400);
    assert.equal((await send(win, { ...create, CorrelationId: correlation() })).status, 400);
    await action(win, { ActionType: "RecordCall", CandidateId: first, ExpectedStatus: 100010000,
      CallOutcome: 100010001, ContactedAt: new Date().toISOString() });
    const reloaded = fixture(storage);
    assert.equal((await send(reloaded, create)).status, 400);
    if (created) assert.ok(JSON.parse(storage.get("offline-preview-uncertain-candidates")).includes(created.os_sr_candid));
  }
});

test("integrated synthetic workspace follows the selected candidate", { timeout: 90000 }, async () => {
  const child = spawn(process.execPath, ["tools/preview/server.cjs"], {
    cwd: path.resolve(__dirname, "../.."), env: { ...process.env, PREVIEW_PORT: "0" },
    stdio: ["ignore", "pipe", "pipe"]
  });
  let browser;
  try {
    const port = await new Promise((resolve, reject) => {
      let output = "";
      const timer = setTimeout(() => reject(new Error("preview startup timed out")), 10000);
      child.stdout.on("data", data => {
        output += data;
        const match = output.match(/http:\/\/127\.0\.0\.1:(\d+)\//);
        if (match) { clearTimeout(timer); resolve(match[1]); }
      });
      child.once("error", error => { clearTimeout(timer); reject(error); });
      child.once("exit", code => { clearTimeout(timer); reject(new Error(`preview exited ${code}`)); });
    });
    const origin = `http://127.0.0.1:${port}`;
    browser = await chromium.launch({ executablePath: "/usr/bin/chromium", headless: true,
      args: ["--disable-background-networking", "--no-sandbox"] });
    for (const [label, viewport] of [["desktop", { width: 1440, height: 1000 }], ["narrow", { width: 390, height: 844 }]]) {
      const context = await browser.newContext({ viewport, serviceWorkers: "block", reducedMotion: "reduce" });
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
        page.on("dialog", dialog => dialog.accept());
        await page.goto(origin);
        const f = page.frameLocator("iframe");
        const shot = async name => {
          if (process.env.COPILOT_ARTIFACTS_DIR) await page.screenshot({
            path: path.join(process.env.COPILOT_ARTIFACTS_DIR, `unified-${label}-${name}.png`)
          });
        };
        await f.locator("#candidate-rows tr.candidate-row").first().waitFor();
        const frame = page.frames().find(item => item.url().includes("candidate-console.html"));
        await f.locator("#open-create-candidate").focus();
        await page.keyboard.press("Enter");
        assert.equal(await frame.evaluate(() => document.activeElement.id), "candidate-name");
        assert.equal(await f.locator("#candidate-create-panel").getByLabel("Candidate Name").getAttribute("required"), "");
        await page.keyboard.press("Tab");
        assert.equal(await frame.evaluate(() => document.activeElement.id), "candidate-email");
        await f.locator("#close-create-candidate").focus();
        await page.keyboard.press("Enter");
        assert.equal(await frame.evaluate(() => document.activeElement.id), "open-create-candidate");

        await frame.evaluate(id => {
          const original = Xrm.WebApi.retrieveRecord;
          window.delayedCandidateStarted = false;
          window.delayedCandidateConsumed = false;
          const barrier = new Promise(resolve => { window.releaseCandidateRead = resolve; });
          Xrm.WebApi.retrieveRecord = async (name, value, ...rest) => {
            if (name === "os_sr_cand" && value === id && !window.delayedCandidateStarted) {
              window.delayedCandidateStarted = true;
              await barrier;
              const result = await original(name, value, ...rest);
              window.delayedCandidateConsumed = true;
              return result;
            }
            return original(name, value, ...rest);
          };
        }, candidate(1));
        await f.locator("#candidate-rows tr.candidate-row").nth(0).click();
        await frame.waitForFunction(() => window.delayedCandidateStarted);
        await f.locator("#close-detail").click();
        await f.locator("#candidate-rows tr.candidate-row").nth(1).click();
        await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
        await f.locator("#preview-composition").selectOption("synthetic");
        await f.locator("#preview-candidate").getByText("CAND-SYNTHETIC-02", { exact: false }).waitFor();
        await f.locator("#close-detail").click();
        await f.locator("#candidate-rows tr.candidate-row").nth(0).click();
        await f.locator("#preview-candidate").getByText("CAND-SYNTHETIC-01", { exact: false }).waitFor();
        await frame.evaluate(() => window.releaseCandidateRead());
        await frame.waitForFunction(() => window.delayedCandidateConsumed);
        assert.match(await f.locator("#preview-candidate").innerText(), /CAND-SYNTHETIC-01/);
        assert.equal(await f.locator("#preview-book").isDisabled(), true);
        await f.locator("#close-detail").focus();
        await page.keyboard.press("Enter");
        assert.equal(await frame.evaluate(() => document.activeElement.dataset.candidateId), candidate(1));

        await f.locator("#candidate-search").fill("CAND-SYNTHETIC-01");
        await f.locator("#candidate-rows tr.candidate-row").first().focus();
        await page.keyboard.press("Enter");
        await f.locator("#preview-candidate").getByText("CAND-SYNTHETIC-01", { exact: false }).waitFor();
        await shot("detail");
        await f.locator("#call-outcome").selectOption("100010000");
        await f.locator("#submit-call").click();
        await f.locator("#notice").getByText(/Waiting Manual Scheduling/).waitFor();
        await f.locator("#preview-grid button").first().waitFor();
        await shot("calendar");
        assert.ok(await f.locator("#preview-grid button.busy:disabled").count());
        assert.ok(await f.locator("#preview-grid button.unknown:disabled").count());
        const ratios = await frame.evaluate(() => {
          const luminance = value => {
            const rgb = value.match(/\d+/g).slice(0, 3).map(Number).map(n => {
              const v = n / 255;
              return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
            });
            return 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2];
          };
          return ["free", "busy", "unknown"].map(type => {
            const style = getComputedStyle(document.querySelector(`#preview-grid button.${type}`));
            const a = luminance(style.color), b = luminance(style.backgroundColor);
            return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
          });
        });
        assert.ok(ratios.every(ratio => ratio >= 4.5), `slot text contrast: ${ratios}`);
        assert.equal(await f.locator("#preview-workspace").getByLabel("Format").count(), 1);
        assert.equal(await f.locator("#preview-ta").evaluate(el => el.labels[0].firstChild.textContent.trim()), "TA");
        assert.equal(await f.locator("#preview-result").getAttribute("role"), "status");
        await f.locator("#preview-availability").focus();
        await page.keyboard.press("Tab");
        assert.equal(await frame.evaluate(() => document.activeElement.matches("#preview-grid button.free")), true);
        assert.equal(await frame.evaluate(() => {
          const s = getComputedStyle(document.activeElement);
          return document.activeElement.matches(":focus-visible") && s.outlineStyle !== "none" && parseFloat(s.outlineWidth) >= 2;
        }), true);
        await page.keyboard.press("Space");
        assert.equal(await f.locator("#preview-grid button.free").first().getAttribute("aria-pressed"), "true");
        for (const [control, value] of [["#preview-ta", "55555555-5555-4555-8555-555555555555"],
          ["#preview-duration", "45"], ["#preview-mode", "offline"],
          ["#preview-room", "66666666-6666-4666-8666-666666666666"]]) {
          await f.locator(control).selectOption(value);
          assert.equal(await f.locator("#preview-book").isDisabled(), true);
          await f.locator("#preview-grid button.free").first().click();
        }
        await f.locator("#preview-date").fill(new Date(Date.now() + 16 * 86400000).toISOString().slice(0, 10));
        assert.equal(await f.locator("#preview-book").isDisabled(), true);
        await f.locator("#preview-availability").selectOption("ta-busy");
        assert.equal(await f.locator("#preview-grid button.free").count(), 0);
        assert.equal(await f.locator("#preview-book").isDisabled(), true);
        await f.locator("#preview-availability").selectOption("free");
        await f.locator("#preview-grid button.free").first().click();
        const otherWrite = await frame.evaluate(async id => {
          const response = await fetch("/api/data/v9.2/os_sr_cact", { method: "POST",
            body: JSON.stringify({ ActionType: "RecordCall", CandidateId: id, ExpectedStatus: 100010000,
              CallOutcome: 100010001, ContactedAt: new Date().toISOString(), CorrelationId: crypto.randomUUID() }) });
          return response.status;
        }, candidate(2));
        assert.equal(otherWrite, 200);
        await f.locator("#preview-book").click();
        await f.locator("#preview-result").getByText(/context changed/i).waitFor();
        assert.equal((await frame.evaluate(id => window.previewFixture.snapshot(id), candidate(1))).schedules.length, 0);
        await f.locator("#preview-grid button.free").first().click();
        await f.locator("#preview-action-scenario").selectOption("denied");
        await f.locator("#preview-book").click();
        await f.locator("#preview-result").getByText(/rejected without changes/i).waitFor();
        assert.equal((await frame.evaluate(id => window.previewFixture.snapshot(id), candidate(1))).schedules.length, 0);
        await f.locator("#preview-action-scenario").selectOption("success");
        await f.locator("#preview-grid button.free").first().click();
        await f.locator("#preview-mode").selectOption("offline");
        assert.equal(await f.locator("#preview-book").isDisabled(), true);
        await f.locator("#preview-availability").selectOption("free");
        await f.locator("#preview-grid button.free").first().click();
        await shot("offline");
        await f.locator("#preview-mode").selectOption("online");
        await f.locator("#preview-grid button.free").first().click();
        await shot("online");
        await f.locator("#preview-book").focus();
        await page.keyboard.press("Enter");
        await f.locator("#preview-result").getByText(/recorded and read back/).waitFor();
        assert.equal(await frame.evaluate(() => document.activeElement.id), "preview-result");
        const snapshot = () => frame.evaluate(id => window.previewFixture.snapshot(id), candidate(1));
        const booked = await snapshot();
        assert.equal(booked.schedules.length, 1);
        assert.equal(booked.receipts.length, 1);
        assert.equal(booked.candidate.os_sr_cand_stat, 100010003);
        await shot("booked");
        await f.locator("#preview-grid button.free").nth(2).click();
        await f.locator("#preview-reason").fill("Synthetic rejected reschedule");
        await f.locator("#preview-action-scenario").selectOption("denied");
        await f.locator("#preview-book").click();
        await f.locator("#preview-result").getByText(/rejected without changes/i).waitFor();
        await f.locator("#close-detail").click();
        await f.locator("#candidate-search").fill("CAND-SYNTHETIC-02");
        await f.locator("#candidate-rows tr.candidate-row").getByText("CAND-SYNTHETIC-02", { exact: true }).waitFor();
        await f.locator("#candidate-rows tr.candidate-row").first().click();
        await f.locator("#preview-candidate").getByText("CAND-SYNTHETIC-02", { exact: false }).waitFor();
        await f.locator("#close-detail").click();
        await f.locator("#candidate-search").fill("CAND-SYNTHETIC-01");
        await f.locator("#candidate-rows tr.candidate-row").getByText("CAND-SYNTHETIC-01", { exact: true }).waitFor();
        await f.locator("#candidate-rows tr.candidate-row").first().click();
        await f.locator("#preview-candidate").getByText("CAND-SYNTHETIC-01", { exact: false }).waitFor();
        assert.doesNotMatch(await f.locator("#preview-result").innerText(), /booking recorded and read back/i);
        await f.locator("#preview-action-scenario").selectOption("success");
        await f.locator("#preview-grid button.free").nth(2).click();
        await f.locator("#preview-reason").fill("Synthetic reschedule");
        await shot("reschedule");
        await f.locator("#preview-book").click();
        await f.locator("#preview-result").getByText(/reschedule recorded and read back/i).waitFor();
        const moved = await snapshot();
        assert.equal(moved.schedules.length, 2);
        assert.equal(moved.receipts.length, 2);
        assert.equal(moved.candidate.os_sr_cand_stat, 100010000);
        await f.locator("#recruitment-progress").getByText(/Contact — Current: Need Call Candidate/).waitFor();
        assert.equal((await frame.evaluate(id => window.previewFixture.snapshot(id), candidate(2))).schedules.length, 0);
        await f.locator("#close-detail").click();
        await f.locator("#candidate-search").fill("CAND-SYNTHETIC-02");
        await f.locator("#candidate-rows tr.candidate-row").getByText("CAND-SYNTHETIC-02", { exact: true }).waitFor();
        await f.locator("#candidate-rows tr.candidate-row").first().click();
        await f.locator("#preview-candidate").getByText("CAND-SYNTHETIC-02", { exact: false }).waitFor();
        assert.equal(await f.locator("#preview-book").isDisabled(), true);
        await f.locator("#call-outcome").selectOption("100010000");
        await f.locator("#submit-call").click();
        await f.locator("#notice").getByText(/Waiting Manual Scheduling/).waitFor();
        await f.locator("#preview-mode").selectOption("offline");
        await f.locator("#preview-grid button.free").nth(4).click();
        await f.locator("#preview-book").click();
        await f.locator("#preview-result").getByText(/booking recorded and read back/i).waitFor();
        const secondSnapshot = () => frame.evaluate(id => window.previewFixture.snapshot(id), candidate(2));
        const offline = await secondSnapshot();
        assert.equal(offline.candidate.os_sr_cand_stat, 100010003);
        assert.equal(offline.receipts.length, 1);
        await f.locator("#cancel-round1-button").click();
        await f.locator("#cancellation-reason").fill("Synthetic cancellation");
        await shot("cancel");
        await f.locator("#confirm-cancellation").click();
        await f.locator("#notice").getByText(/schedule cancelled and preserved/).waitFor();
        const cancelled = await secondSnapshot();
        assert.equal(cancelled.candidate.os_sr_cand_stat, 100010000);
        await f.locator("#recruitment-progress").getByText(/Contact — Current: Need Call Candidate/).waitFor();
        assert.equal(cancelled.schedules.find(row => row.os_sr_intvid === offline.activeScheduleId).os_sr_intv_stat, 100000002);
        await f.locator(".workspace-history summary").click();
        await f.locator("#status-history-rows").scrollIntoViewIfNeeded();
        await shot("history");
        await f.locator("#close-detail").click();
        await f.locator("#candidate-search").fill("CAND-SYNTHETIC-03");
        await f.locator("#candidate-rows tr.candidate-row").getByText("CAND-SYNTHETIC-03", { exact: true }).waitFor();
        await f.locator("#candidate-rows tr.candidate-row").first().click();
        await f.locator("#preview-candidate").getByText("CAND-SYNTHETIC-03", { exact: false }).waitFor();
        assert.equal(await f.locator("#preview-book").isDisabled(), true);
        await f.locator("#call-outcome").selectOption("100010000");
        await f.locator("#submit-call").click();
        await f.locator("#notice").getByText(/Waiting Manual Scheduling/).waitFor();
        await f.locator("#preview-availability").selectOption("unknown");
        assert.equal(await f.locator("#preview-grid button.free").count(), 0);
        await f.locator("#preview-availability").selectOption("free");
        await f.locator("#preview-grid button.free").first().click();
        await f.locator("#preview-action-scenario").selectOption("lost-response");
        await f.locator("#preview-book").click();
        await f.locator("#preview-result").getByText(/outcome uncertain/i).waitFor();
        assert.equal(await f.locator("#preview-book").isDisabled(), true);
        const uncertain = await frame.evaluate(id => window.previewFixture.snapshot(id), candidate(3));
        assert.equal(uncertain.schedules.length, 1);
        assert.equal(uncertain.coreUncertain, true);
        await f.locator("#preview-composition").selectOption("native");
        assert.equal(await f.locator("#preview-composition").inputValue(), "synthetic");
        await frame.evaluate(() => document.getElementById("refresh-button").click());
        await frame.waitForFunction(() => !!document.querySelector("#detail-panel").dataset.stage);
        await f.locator("#preview-composition").selectOption("native");
        assert.equal(await f.locator("#preview-composition").inputValue(), "synthetic");
        await frame.evaluate(() => document.getElementById("preview-book").dispatchEvent(
          new MouseEvent("click", { bubbles: true })));
        const afterRetry = await frame.evaluate(id => window.previewFixture.snapshot(id), candidate(3));
        assert.deepEqual(afterRetry.schedules, uncertain.schedules);
        assert.deepEqual(afterRetry.histories, uncertain.histories);
        assert.deepEqual(afterRetry.receipts, uncertain.receipts);
        const secondAfter = await secondSnapshot();
        assert.deepEqual(secondAfter.candidate, cancelled.candidate);
        assert.deepEqual(secondAfter.schedules, cancelled.schedules);
        assert.deepEqual(secondAfter.histories, cancelled.histories);
        assert.deepEqual(secondAfter.receipts, cancelled.receipts);
        await shot("uncertain");
        assert.deepEqual(external, []);
        assert.deepEqual(errors, []);
      } finally { await context.close(); }
    }
  } finally {
    if (browser) await browser.close();
    child.kill("SIGTERM");
  }
});
