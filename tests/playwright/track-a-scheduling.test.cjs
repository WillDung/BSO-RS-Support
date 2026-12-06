"use strict";

// Offline browser characterization only: all platform responses are synthetic.
// NODE_PATH=/opt/hostedtoolcache/node/24.22.1/x64/lib/node_modules/@playwright/mcp/node_modules \
//   /opt/hostedtoolcache/node/24.22.1/x64/bin/node --test tests/playwright/track-a-scheduling.test.cjs
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const { chromium } = require("playwright");

const resources = path.join(__dirname, "../../solutions/CandidateConsole/WebResources/os_/bso");
const origin = "https://console.example.invalid";
const actor = "cccccccc-cccc-4ccc-8ccc-cccccccccccc";
const org = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
const ta = ["11111111-1111-4111-8111-111111111111", "22222222-2222-4222-8222-222222222222"];
const rooms = ["33333333-3333-4333-8333-333333333333", "44444444-4444-4444-8444-444444444444"];
const candidates = ["aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", "dddddddd-dddd-4ddd-8ddd-dddddddddddd"].map((id, i) => ({
  os_sr_candid: id, os_sr_cand_cnum: `CAND-SYNTHETIC-${i + 1}`,
  os_sr_cand_nm: `Synthetic Candidate ${i + 1}`, os_sr_cand_eml: `candidate${i + 1}@example.invalid`,
  os_sr_cand_stat: 100010002, _os_sr_cand_ta_value: ta[0], createdon: "2026-01-01T00:00:00Z"
}));
const metadata = {
  os_sr_cand: ["os_sr_candid", "os_sr_cand_nm", "os_sr_cands"],
  os_sr_call: ["os_sr_callid", "os_sr_call_ref", "os_sr_calls"],
  os_sr_csh: ["os_sr_cshid", "os_sr_csh_cact", "os_sr_cshs"],
  os_sr_intv: ["os_sr_intvid", "os_sr_intv_rnd", "os_sr_intvs"],
  os_sr_pos: ["os_sr_posid", "os_sr_pos_ttl", "os_sr_poses"],
  os_sr_csrc: ["os_sr_csrcid", "os_sr_csrc_nm", "os_sr_csrcs"],
  os_sr_ta: ["os_sr_taid", "os_sr_ta_nm", "os_sr_tas"],
  os_sr_loc: ["os_sr_locid", "os_sr_loc_nm", "os_sr_locs"]
};
const refs = {
  os_sr_ta: ta.map((id, i) => ({ os_sr_taid: id, os_sr_ta_nm: `Synthetic TA ${i + 1}`, statecode: 0 })),
  os_sr_loc: rooms.map((id, i) => ({ os_sr_locid: id, os_sr_loc_nm: `Synthetic Room ${i + 1}`, statecode: 0 }))
};
const capability = (requestEnabled = false, manual = true) => ({
  schemaVersion: 1, providerOperational: false, availabilityRequestEnabled: requestEnabled,
  manualSchedulingOperational: manual
});
const reply = (data) => ({ ResultCode: "AvailabilityRead", ScopedData: JSON.stringify(data) });

function platformScript() {
  return `
    const metadata = ${JSON.stringify(metadata)}, candidates = ${JSON.stringify(candidates)}, refs = ${JSON.stringify(refs)};
    const globalContext = { getClientUrl: () => ${JSON.stringify(origin)},
      organizationSettings: { organizationId: ${JSON.stringify(org)} },
      userSettings: { userId: ${JSON.stringify(actor)} } };
    window.GetGlobalContext = () => globalContext;
    window.Xrm = {
      Utility: { getGlobalContext: () => globalContext, getEntityMetadata: async (name) => {
        if (!metadata[name]) throw new Error("UNEXPECTED_METADATA");
        const [PrimaryIdAttribute, PrimaryNameAttribute, EntitySetName] = metadata[name];
        return { PrimaryIdAttribute, PrimaryNameAttribute, EntitySetName };
      } },
      WebApi: {
        retrieveRecord: async (name, id) => {
          const row = name === "os_sr_cand" ? candidates.find(x => x.os_sr_candid === id) :
            (refs[name] || []).find(x => x[metadata[name][0]] === id);
          if (!row) throw new Error("UNEXPECTED_RECORD_READ");
          return { ...row };
        },
        retrieveMultipleRecords: async (name) => {
          if (!metadata[name] || name === "os_sr_cand") throw new Error("UNEXPECTED_LIST_READ");
          return { entities: refs[name] || [] };
        }
      },
      Navigation: { openAlertDialog: async () => { throw new Error("UNEXPECTED_SUCCESS_DIALOG"); } }
    };`;
}

function environmentScript() {
  return `Object.defineProperty(window, "BsoRsCandidateConsoleConfiguration", { value: Object.freeze(${JSON.stringify({
    mode: "PROD", environmentId: actor, organizationId: org, organizationUrl: origin,
    candidateCoreEnabled: true, syntheticDataOnly: false, candidateOperationMode: "BsoSynthetic",
    normalModeEnabled: false, devDirectWriteFallbackEnabled: false, diagnosticsMode: "OFF"
  })}) });`;
}

async function openConsole(browser, handleAction) {
  const context = await browser.newContext({ serviceWorkers: "block", reducedMotion: "reduce" });
  const requests = [], unexpected = [], pending = new Set(), errors = [];
  await context.route("**/*", async (route) => {
    const request = route.request(), url = new URL(request.url());
    if (url.origin !== origin) {
      unexpected.push(`${request.method()} ${url.origin}${url.pathname}`);
      return route.abort();
    }
    if (request.method() === "POST" && url.pathname === "/api/data/v9.2/os_sr_cact") {
      const body = request.postDataJSON();
      requests.push(body);
      try {
        return await route.fulfill(await handleAction(body, pending));
      } catch {
        unexpected.push(`UNEXPECTED_ACTION ${body.ActionType}`);
        return route.abort();
      }
    }
    if (request.method() !== "GET") {
      unexpected.push(`${request.method()} ${url.pathname}`);
      return route.abort();
    }
    if (url.pathname === "/api/data/v9.2/os_sr_cands") {
      return route.fulfill({ json: { value: candidates, "@odata.count": candidates.length } });
    }
    if (url.pathname === "/ClientGlobalContext.js.aspx") {
      return route.fulfill({ contentType: "application/javascript", body: platformScript() });
    }
    const filename = path.posix.basename(url.pathname);
    const allowed = new Set(["candidate-console.html", "candidate-console.css",
      "candidate-console-environment.js", "candidate-console-policy.js", "candidate-console.js"]);
    if (!url.pathname.startsWith("/os_/bso/") || !allowed.has(filename)) {
      unexpected.push(`${request.method()} ${url.pathname}`);
      return route.abort();
    }
    return route.fulfill({
      contentType: filename.endsWith(".html") ? "text/html" : filename.endsWith(".css") ? "text/css" : "application/javascript",
      body: filename === "candidate-console-environment.js" ? environmentScript() : fs.readFileSync(path.join(resources, filename))
    });
  });
  await context.setOffline(true);
  await context.addInitScript(() => {
    window.consumedCoreResponses = [];
    const fetch = window.fetch;
    window.fetch = async (...args) => {
      const response = await fetch(...args);
      if (args[1]?.body && String(args[0]).endsWith("/os_sr_cact")) {
        const correlation = JSON.parse(args[1].body).CorrelationId;
        const text = response.text.bind(response);
        response.text = async () => {
          const result = await text();
          setTimeout(() => window.consumedCoreResponses.push(correlation), 0);
          return result;
        };
      }
      return response;
    };
  });
  const page = await context.newPage();
  page.setDefaultTimeout(5000);
  page.on("dialog", dialog => dialog.accept());
  page.on("pageerror", (error) => errors.push(error.message));
  try {
    await page.goto(`${origin}/os_/bso/candidate-console.html`, { waitUntil: "load", timeout: 10000 });
    await page.locator("#candidate-rows tr.candidate-row").first().waitFor();
  } catch (error) {
    await context.close();
    throw error;
  }
  return { context, page, requests, unexpected, pending, errors };
}

async function openCandidate(page, index = 0) {
  if (await page.locator("#detail-panel").isVisible()) {
    await page.locator("#close-detail").click();
  }
  await page.locator("#candidate-rows tr.candidate-row").nth(index).focus();
  await page.keyboard.press("Enter");
  await page.locator("#schedule-round1-button").waitFor({ state: "visible" });
}

async function openSchedule(page) {
  await page.locator("#schedule-round1-button").click();
  await page.locator("#scheduling-panel").waitFor({ state: "visible" });
}

function futureWeekday(offset = 7) {
  const date = new Date(Date.now() + offset * 86400000);
  while ([0, 6].includes(date.getUTCDay())) date.setUTCDate(date.getUTCDate() + 1);
  return date.toISOString().slice(0, 10);
}

async function fillOffline(page) {
  await page.locator('label:has(#scheduling-interview-type-offline)').click();
  await page.locator("#scheduling-date").fill(futureWeekday());
  await page.locator("#scheduling-ta").selectOption(ta[0]);
  await page.locator("#scheduling-location").selectOption(rooms[0]);
}

async function noSlots(page) {
  assert.equal(await page.locator("#scheduling-booking-confirm").isDisabled(), true);
  assert.equal(await page.locator("#scheduling-slot").isDisabled(), true);
  assert.equal(await page.locator("#scheduling-slot-grid button:not(:disabled)").count(), 0);
}

function deferred(pending, correlationId) {
  return new Promise((resolve) => {
    const release = (value) => { pending.delete(release); resolve(value); };
    release.correlationId = correlationId;
    pending.add(release);
  });
}

function syntheticAvailable(body) {
  const start = Date.parse(body.StartAt);
  const intervals = Array.from({ length: 16 }, (_, index) => {
    const time = start + index * 1800000;
    return { startUtc: new Date(time).toISOString(),
      endUtc: new Date(time + 1800000).toISOString(), state: index === 0 ? "Free" : "Unknown" };
  });
  return { schemaVersion: 1, state: "Ready", queryId: body.CorrelationId,
    correlationId: body.CorrelationId, candidateId: body.CandidateId, actorId: actor,
    roomId: body.LocationId, taId: body.InterviewerId,
    date: new Date(start + 7 * 3600000).toISOString().slice(0, 10),
    interviewType: "Offline", timeZone: "SE Asia Standard Time",
    requestedCalendars: [{ role: "TA", referenceId: body.InterviewerId },
      { role: "Room", referenceId: body.LocationId }],
    coverageStatus: "Complete", providerStatus: "VerifiedFreeBusy", intervals,
    evidenceId: "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee",
    observedAtUtc: new Date(Date.now() - 1000).toISOString(),
    expiresAtUtc: new Date(Date.now() + 60000).toISOString(),
    slots: [{ startUtc: intervals[0].startUtc, endUtc: intervals[0].endUtc,
      evidenceCorrelationId: body.CorrelationId }] };
}

async function releaseResponse(page, release, response) {
  release(response);
  await page.waitForFunction((id) => window.consumedCoreResponses.includes(id), release.correlationId);
}

async function closeHarness(harness) {
  for (const release of harness.pending) release({ status: 503, json: { error: { code: "0x80040265" } } });
  await harness.context.close();
  assert.deepEqual(harness.unexpected, []);
  assert.deepEqual(harness.errors, []);
}

test("actual scheduling Console: manual, unavailable provider and delayed responses", { timeout: 90000 }, async (t) => {
  let browser;
  try {
    browser = await chromium.launch({ executablePath: "/usr/bin/chromium", headless: true,
      args: ["--disable-background-networking", "--disable-crash-reporter"], timeout: 10000 });

    await t.test("detached scheduling controls reject events and survive refresh and remount", async () => {
      const h = await openConsole(browser, async (body) => {
        if (body.ActionType === "GetRound1SchedulingCapabilities") return { json: reply(capability()) };
        throw new Error(`Unexpected action ${body.ActionType}`);
      });
      try {
        const p = h.page;
        await openCandidate(p);
        await openSchedule(p);
        await p.waitForFunction(() => !document.querySelector("#scheduling-manual-option").disabled);
        const initialRequests = h.requests.length;
        await p.evaluate(() => {
          const panel = document.getElementById("scheduling-panel");
          window.heldSchedule = { panel, parent: panel.parentNode, next: panel.nextSibling };
          panel.remove();
          for (const id of ["scheduling-method", "scheduling-date", "scheduling-ta", "scheduling-location",
            "scheduling-interview-type-offline", "scheduling-slot"]) {
            panel.querySelector(`#${id}`).dispatchEvent(new Event("change", { bubbles: true }));
          }
          panel.querySelector("#scheduling-form").dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
          document.getElementById("refresh-button").click();
        });
        await p.locator("#schedule-round1-button").waitFor({ state: "visible" });
        await p.waitForFunction(() => document.getElementById("refresh-button").disabled === false);
        assert.equal(h.requests.length, initialRequests);
        assert.equal(await p.evaluate(() => window.heldSchedule.panel.querySelector("#scheduling-time").value), "");
        await p.evaluate(() => {
          const { panel, parent, next } = window.heldSchedule;
          parent.insertBefore(panel, next);
          delete window.heldSchedule;
        });
        await openSchedule(p);
        await p.waitForFunction(() => !document.querySelector("#scheduling-manual-option").disabled);
        await fillOffline(p);
        await p.locator("#scheduling-method").selectOption("manual");
        await p.locator("#scheduling-time").fill("09:10");
        await p.locator("#scheduling-end-time").fill("09:25");
        assert.equal(await p.locator("#save-schedule").isEnabled(), true);
        assert.equal(h.requests.some(x => ["MarkRound1Scheduled", "RecordManualRound1Schedule"].includes(x.ActionType)), false);
      } finally { await closeHarness(h); }
    });

    await t.test("pending automatic recheck rejects competing submits and navigation", async () => {
      let availabilityReads = 0, pendingBody;
      const h = await openConsole(browser, async (body, pending) => {
        if (body.ActionType === "GetRound1SchedulingCapabilities") {
          return { json: reply({ ...capability(true), providerOperational: true }) };
        }
        if (body.ActionType === "GetRound1Availability") {
          availabilityReads++;
          if (availabilityReads === 1) return { json: reply(syntheticAvailable(body)) };
          pendingBody = body;
          return deferred(pending, body.CorrelationId);
        }
        if (body.ActionType === "MarkRound1Scheduled") {
          return { status: 503, json: { error: { code: "0x80040265" } } };
        }
        throw new Error(`Unexpected action ${body.ActionType}`);
      });
      try {
        const p = h.page;
        await openCandidate(p);
        await openSchedule(p);
        await p.waitForFunction(() => !document.querySelector("#scheduling-manual-option").disabled);
        await fillOffline(p);
        await p.locator("#scheduling-slot-grid button:not(:disabled)").first().click();
        await p.locator("#save-schedule").click();
        await p.waitForFunction(() => document.querySelector("#scheduling-form").getAttribute("aria-busy") === "true");
        assert.equal(h.pending.size, 1);
        await p.evaluate(() => {
          document.querySelector("#scheduling-form").dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
          document.querySelector("#close-detail").click();
        });
        assert.equal(await p.locator("#detail-panel").isVisible(), true);
        assert.equal(h.requests.filter(x => x.ActionType === "MarkRound1Scheduled").length, 0);
        await releaseResponse(p, [...h.pending][0], { json: reply(syntheticAvailable(pendingBody)) });
        await p.locator("#notice").getByText(/Schedule persistence or refresh could not be confirmed/).waitFor();
        const writes = h.requests.filter(x => x.ActionType === "MarkRound1Scheduled");
        assert.equal(writes.length, 1);
        assert.equal(writes[0].CandidateId, candidates[0].os_sr_candid);
        assert.equal(writes[0].InterviewerId, ta[0]);
        assert.equal(writes[0].LocationId, rooms[0]);
      } finally { await closeHarness(h); }
    });

    await t.test("provider unavailable, Online and Offline fail closed; manual server rejection is not success", async () => {
      const h = await openConsole(browser, async (body) => {
        if (body.ActionType === "GetRound1SchedulingCapabilities") return { json: reply(capability()) };
        if (body.ActionType === "RecordManualRound1Schedule") return {
          status: 400, json: { error: { code: "0x80040265", message: "DATAVERSE_OPERATION_REJECTED" } }
        };
        throw new Error(`Unexpected action ${body.ActionType}`);
      });
      try {
        const p = h.page;
        await openCandidate(p);
        await openSchedule(p);
        await p.waitForFunction(() => !document.querySelector("#scheduling-manual-option").disabled);
        await p.locator('label:has(#scheduling-interview-type-online)').click();
        await p.locator("#scheduling-date").fill(futureWeekday());
        await p.locator("#scheduling-ta").selectOption(ta[0]);
        assert.equal(await p.locator("#scheduling-location-field").isHidden(), true);
        await noSlots(p);
        assert.equal(await p.locator("#save-schedule").isDisabled(), true);
        await fillOffline(p);
        await p.waitForFunction(() => document.querySelector("#scheduling-availability-status").textContent.includes("Chưa thể kiểm tra"));
        await noSlots(p);
        assert.equal(h.requests.filter(x => x.ActionType === "GetRound1Availability").length, 0);
        await p.locator("#scheduling-method").selectOption("manual");
        await p.locator("#scheduling-time").fill("09:10");
        await p.locator("#scheduling-end-time").fill("09:00");
        assert.equal(await p.locator("#save-schedule").isDisabled(), true);
        await p.locator("#scheduling-time").fill("09:10");
        await p.locator("#scheduling-end-time").fill("09:25");
        assert.equal(await p.locator("#save-schedule").isEnabled(), true);
        assert.match(await p.locator("#scheduling-manual-warning").textContent(), /availability not checked/i);
        const prevented = await p.evaluate(() => {
          const panel = document.getElementById("scheduling-panel");
          const form = document.getElementById("scheduling-form");
          const submit = () => !form.dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
          panel.hidden = true;
          const hidden = submit();
          panel.hidden = false;
          const parent = panel.parentNode, next = panel.nextSibling;
          panel.remove();
          const detached = submit();
          parent.insertBefore(panel, next);
          return { hidden, detached };
        });
        assert.deepEqual(prevented, { hidden: true, detached: true });
        assert.equal(h.requests.filter(x => x.ActionType === "RecordManualRound1Schedule").length, 0);
        await p.locator("#save-schedule").click();
        await p.locator("#notice").getByText(/Schedule persistence or refresh could not be confirmed/).waitFor();
        const mutations = h.requests.filter(x => x.ActionType === "RecordManualRound1Schedule");
        assert.equal(mutations.length, 1);
        assert.equal(mutations[0].CandidateId, candidates[0].os_sr_candid);
        assert.equal(mutations[0].InterviewerId, ta[0]);
        assert.equal(mutations[0].LocationId, rooms[0]);
        assert.equal(mutations[0].StartAt, `${futureWeekday()}T02:10:00.000Z`);
        assert.equal(mutations[0].EndAt, `${futureWeekday()}T02:25:00.000Z`);
        assert.equal(h.requests.some(x => x.ActionType === "MarkRound1Scheduled"), false);
        assert.equal(await p.locator("#schedule-round1-button").isDisabled(), true);
        await noSlots(p);
      } finally { await closeHarness(h); }
    });

    await t.test("uncertain manual submission blocks duplicate for that Candidate", async () => {
      const h = await openConsole(browser, async (body, pending) => {
        if (body.ActionType === "GetRound1SchedulingCapabilities") return { json: reply(capability()) };
        if (body.ActionType === "RecordManualRound1Schedule") return deferred(pending, body.CorrelationId);
        throw new Error(`Unexpected action ${body.ActionType}`);
      });
      try {
        const p = h.page;
        await openCandidate(p);
        await openSchedule(p);
        await p.waitForFunction(() => !document.querySelector("#scheduling-manual-option").disabled);
        await fillOffline(p);
        await p.locator("#scheduling-method").selectOption("manual");
        await p.locator("#scheduling-time").fill("09:10");
        await p.locator("#scheduling-end-time").fill("09:25");
        await p.locator("#scheduling-notes").fill("Synthetic note");
        await p.locator("#save-schedule").click();
        await p.waitForFunction(() => document.querySelector("#scheduling-form").getAttribute("aria-busy") === "true");
        assert.equal(await p.locator("#save-schedule").isDisabled(), true);
        assert.equal(h.pending.size, 1);
        await releaseResponse(p, [...h.pending][0], { status: 503, json: { error: { code: "0x80040265" } } });
        await p.locator("#notice").getByText(/Schedule persistence or refresh could not be confirmed/).waitFor();
        const writes = h.requests.filter(x => x.ActionType === "RecordManualRound1Schedule");
        assert.equal(writes.length, 1);
        assert.equal(writes[0].CandidateId, candidates[0].os_sr_candid);
        assert.equal(writes[0].InterviewerId, ta[0]);
        assert.equal(writes[0].LocationId, rooms[0]);
        assert.equal(writes[0].Notes, "Synthetic note");
        assert.equal(writes[0].StartAt, `${futureWeekday()}T02:10:00.000Z`);
        assert.equal(writes[0].EndAt, `${futureWeekday()}T02:25:00.000Z`);
        assert.equal(await p.locator("#schedule-round1-button").isDisabled(), true);
        await openCandidate(p, 1);
        await openSchedule(p);
        await p.waitForFunction(() => !document.querySelector("#scheduling-manual-option").disabled);
        assert.match(await p.locator("#scheduling-candidate").inputValue(), /Candidate 2/);
        assert.equal(await p.locator("#scheduling-notes").inputValue(), "");
        await openCandidate(p);
        assert.equal(await p.locator("#schedule-round1-button").isDisabled(), true);
        assert.equal(h.requests.filter(x => x.ActionType === "RecordManualRound1Schedule").length, 1);
      } finally { await closeHarness(h); }
    });

    await t.test("late capability for prior Candidate cannot enable manual scheduling", async () => {
      const h = await openConsole(browser, async (body, pending) => {
        if (body.ActionType !== "GetRound1SchedulingCapabilities") throw new Error("Unexpected action");
        if (body.CandidateId === candidates[0].os_sr_candid) return deferred(pending, body.CorrelationId);
        return { json: reply(capability(false, false)) };
      });
      try {
        await openCandidate(h.page);
        await openSchedule(h.page);
        await h.page.waitForFunction(() => document.querySelector("#scheduling-availability-status").textContent.includes("Checking"));
        await openCandidate(h.page, 1);
        await openSchedule(h.page);
        await h.page.waitForFunction(() => document.querySelector("#scheduling-availability-status").textContent.includes("Chưa thể"));
        assert.equal(h.pending.size, 1);
        await releaseResponse(h.page, [...h.pending][0], { json: reply(capability(false, true)) });
        assert.equal(await h.page.locator("#scheduling-manual-option").evaluate((option) => option.disabled), true);
        assert.match(await h.page.locator("#scheduling-candidate").inputValue(), /Candidate 2/);
        await noSlots(h.page);
      } finally { await closeHarness(h); }
    });

    for (const changed of ["date", "ta", "room", "candidate"]) {
      await t.test(`late failed availability cannot overwrite changed ${changed}`, async () => {
        const h = await openConsole(browser, async (body, pending) => {
          if (body.ActionType === "GetRound1SchedulingCapabilities") {
            return { json: reply(capability(body.CandidateId === candidates[0].os_sr_candid, true)) };
          }
          if (body.ActionType === "GetRound1Availability") return deferred(pending, body.CorrelationId);
          throw new Error(`Unexpected action ${body.ActionType}`);
        });
        try {
          const p = h.page;
          await openCandidate(p);
          await openSchedule(p);
          await p.waitForFunction(() => !document.querySelector("#scheduling-manual-option").disabled);
          await fillOffline(p);
          await p.waitForFunction(() => document.querySelector("#scheduling-availability-status").textContent.includes("Checking availability"));
          assert.equal(h.pending.size, 1);
          if (changed === "date") await p.locator("#scheduling-date").fill(futureWeekday(14));
          if (changed === "ta") await p.locator("#scheduling-ta").selectOption(ta[1]);
          if (changed === "room") await p.locator("#scheduling-location").selectOption(rooms[1]);
          if (changed === "candidate") {
            await openCandidate(p, 1);
            await openSchedule(p);
            await p.waitForFunction(() => document.querySelector("#scheduling-availability-status").textContent.includes("Chưa thể"));
          }
          const previous = await p.locator("#scheduling-availability-status").textContent();
          await releaseResponse(p, [...h.pending][0],
            { json: reply({ schemaVersion: 1, state: "Failed", errorCode: "AVAILABILITY_PROVIDER_UNAVAILABLE", slots: [] }) });
          assert.equal(await p.locator("#scheduling-availability-status").textContent(), previous);
          assert.equal(await p.locator("#save-schedule").isDisabled(), true);
          await noSlots(p);
          assert.equal(h.requests.some(x => ["MarkRound1Scheduled", "RecordManualRound1Schedule"].includes(x.ActionType)), false);
        } finally { await closeHarness(h); }
      });
    }

    for (const changed of ["method", "generation", "candidate-return"]) {
      await t.test(`late successful availability cannot revive stale ${changed}`, async () => {
        const h = await openConsole(browser, async (body, pending) => {
          if (body.ActionType === "GetRound1SchedulingCapabilities") return { json: reply(capability(true, true)) };
          if (body.ActionType === "GetRound1Availability") return deferred(pending, body.CorrelationId);
          throw new Error(`Unexpected action ${body.ActionType}`);
        });
        try {
          const p = h.page;
          await openCandidate(p);
          await openSchedule(p);
          await p.waitForFunction(() => !document.querySelector("#scheduling-manual-option").disabled);
          await fillOffline(p);
          await p.waitForFunction(() => document.querySelector("#scheduling-availability-status").textContent.includes("Checking availability"));
          const request = h.requests.find(x => x.ActionType === "GetRound1Availability");
          const original = [...h.pending][0];
          if (changed === "method") await p.locator("#scheduling-method").selectOption("manual");
          if (changed === "generation") {
            await p.locator("#scheduling-date").fill(futureWeekday(14));
            await p.locator("#scheduling-date").fill(futureWeekday());
          }
          if (changed === "candidate-return") {
            await openCandidate(p, 1);
            await openSchedule(p);
            await openCandidate(p, 0);
            await openSchedule(p);
            await p.waitForFunction(() => !document.querySelector("#scheduling-manual-option").disabled);
          }
          const previous = await p.locator("#scheduling-availability-status").textContent();
          await releaseResponse(p, original, { json: reply(syntheticAvailable(request)) });
          assert.equal(await p.locator("#scheduling-availability-status").textContent(), previous);
          await noSlots(p);
          assert.equal(await p.locator("#save-schedule").isDisabled(), true);
          assert.equal(h.requests.filter(x => ["MarkRound1Scheduled", "RecordManualRound1Schedule"].includes(x.ActionType)).length, 0);
        } finally { await closeHarness(h); }
      });
    }
  } finally {
    if (browser) await browser.close();
  }
});
