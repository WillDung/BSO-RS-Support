"use strict";

// Offline browser characterization of the checked-in Console, not tenant acceptance.
// NODE_PATH=/opt/hostedtoolcache/node/24.22.1/x64/lib/node_modules/@playwright/mcp/node_modules node --test tests/playwright/track-a-create-call.test.cjs
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const { chromium } = require("playwright");

const root = path.join(__dirname, "../../solutions/CandidateConsole/WebResources/os_/bso");
const origin = "https://console.example.invalid";
const candidateId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const callId = "dddddddd-dddd-4ddd-8ddd-dddddddddddd";
const orgId = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
const actorId = "cccccccc-cccc-4ccc-8ccc-cccccccccccc";
const now = "2026-12-04T10:00:00.000Z";
const notes = "  Synthetic call notes\nSecond line  ";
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
const initialCandidate = {
  os_sr_candid: candidateId, os_sr_cand_cnum: "CAND-SYNTHETIC",
  os_sr_cand_nm: "Synthetic Candidate", os_sr_cand_eml: "candidate@example.invalid",
  os_sr_cand_stat: 100010000, createdon: "2026-01-01T00:00:00Z"
};
const config = {
  mode: "PROD", environmentId: actorId, organizationId: orgId, organizationUrl: origin,
  candidateCoreEnabled: true, syntheticDataOnly: false, candidateOperationMode: "BsoSynthetic",
  normalModeEnabled: false, devDirectWriteFallbackEnabled: false, diagnosticsMode: "OFF"
};

function platformScript() {
  return `
    const metadata = ${JSON.stringify(metadata)};
    const context = {
      getClientUrl: () => ${JSON.stringify(origin)},
      organizationSettings: { organizationId: ${JSON.stringify(orgId)} },
      userSettings: { userId: ${JSON.stringify(actorId)} }
    };
    window.GetGlobalContext = () => context;
    window.Xrm = {
      Utility: {
        getGlobalContext: () => context,
        getEntityMetadata: async (name) => {
          if (!metadata[name]) throw new Error("UNEXPECTED_METADATA");
          const [PrimaryIdAttribute, PrimaryNameAttribute, EntitySetName] = metadata[name];
          return { PrimaryIdAttribute, PrimaryNameAttribute, EntitySetName };
        }
      },
      Navigation: { openAlertDialog: async (dialog) => { window.__dialogs.push(dialog.text); } },
      WebApi: {
        retrieveRecord: async (name, id) => {
          if (name !== "os_sr_cand" || id !== ${JSON.stringify(candidateId)} || !window.__candidate)
            throw new Error("UNEXPECTED_RECORD_READ");
          return { ...window.__candidate };
        },
        retrieveMultipleRecords: async (name) => {
          if (!metadata[name] || name === "os_sr_cand") throw new Error("UNEXPECTED_LIST_READ");
          return { entities: name === "os_sr_call" ? window.__calls.map(row => ({ ...row })) : [] };
        }
      }
    };`;
}

async function openConsole(browser, { existing = false, action, result = "Applied", uncertain = false }) {
  const context = await browser.newContext({ serviceWorkers: "block" });
  const requests = [];
  const unexpected = [];
  let release;
  const gate = new Promise((resolve) => { release = resolve; });
  await context.addInitScript(({ initial, fixed }) => {
    window.__candidate = initial;
    window.__calls = [];
    window.__dialogs = [];
    let sequence = 0;
    Object.defineProperty(crypto, "randomUUID", {
      value: () => `eeeeeeee-eeee-4eee-8eee-${String(++sequence).padStart(12, "0")}`
    });
    const NativeDate = Date;
    window.Date = class extends NativeDate {
      constructor(...args) { super(...(args.length ? args : [fixed])); }
      static now() { return new NativeDate(fixed).getTime(); }
    };
  }, { initial: existing ? initialCandidate : null, fixed: now });
  await context.route("**/*", async (route) => {
    const request = route.request();
    const url = new URL(request.url());
    if (url.origin === origin && url.pathname === "/api/data/v9.2/os_sr_cact" &&
        request.method() === "POST") {
      const payload = request.postDataJSON();
      requests.push(payload);
      if (payload.ActionType !== action) {
        unexpected.push(`POST ${url.pathname}: ${payload.ActionType}`);
        return route.abort();
      }
      await gate;
      if (uncertain) return route.abort("failed");
      if (action === "CreateCandidate") {
        await route.request().frame().page().evaluate((value) => { window.__candidate = value; }, {
          ...initialCandidate, os_sr_cand_nm: payload.CandidateName, os_sr_cand_eml: payload.CandidateEmail
        });
        return route.fulfill({ json: { ResultCode: result, CreatedCandidateId: candidateId, CandidateNumber: "CAND-SYNTHETIC" } });
      }
      await route.request().frame().page().evaluate((value) => { window.__calls = [value]; }, {
        os_sr_callid: callId, _os_sr_call_cand_value: candidateId,
        os_sr_call_corid: payload.CorrelationId, os_sr_call_out: payload.CallOutcome,
        os_sr_call_nts: payload.Notes
      });
      return route.fulfill({ json: { ResultCode: result, CurrentStatus: 100010000, CallLogId: callId } });
    }
    if (url.origin === origin && request.method() === "GET") {
      if (url.pathname === "/api/data/v9.2/os_sr_cands") {
        const row = await request.frame().page().evaluate(() => window.__candidate);
        return route.fulfill({ json: { value: row ? [row] : [], "@odata.count": row ? 1 : 0 } });
      }
      if (url.pathname === "/ClientGlobalContext.js.aspx")
        return route.fulfill({ contentType: "application/javascript", body: platformScript() });
      const name = path.posix.basename(url.pathname);
      const allowed = ["candidate-console.html", "candidate-console.css", "candidate-console-environment.js",
        "candidate-console-policy.js", "candidate-console.js"];
      if (url.pathname === `/os_/bso/${name}` && allowed.includes(name)) {
        const body = name === "candidate-console-environment.js"
          ? `Object.defineProperty(window, "BsoRsCandidateConsoleConfiguration", { value: Object.freeze(${JSON.stringify(config)}) });`
          : fs.readFileSync(path.join(root, name));
        return route.fulfill({ contentType: name.endsWith(".html") ? "text/html" :
          name.endsWith(".css") ? "text/css" : "application/javascript", body });
      }
    }
    unexpected.push(`${request.method()} ${url.origin}${url.pathname}`);
    return route.abort();
  });
  await context.setOffline(true);
  const page = await context.newPage();
  await page.goto(`${origin}/os_/bso/candidate-console.html`, { waitUntil: "load" });
  await page.locator("#open-create-candidate").waitFor({ state: "visible" });
  await page.waitForFunction(() => !document.querySelector("#open-create-candidate").disabled);
  return { context, page, requests, unexpected, release };
}

async function waitForRequest(requests) {
  for (let i = 0; i < 200 && requests.length === 0; i++) {
    await new Promise((resolve) => setTimeout(resolve, 10));
  }
  assert.equal(requests.length, 1, "one request must reach the offline interceptor");
}

for (const action of ["CreateCandidate", "RecordCall"]) {
  for (const result of ["Applied", "DuplicateReplay", "uncertain"]) {
    test(`${action}: ${result}, in-flight duplicate and post-outcome behavior`, async () => {
      const browser = await chromium.launch({
        executablePath: "/usr/bin/chromium", headless: true, args: ["--disable-background-networking", "--no-sandbox"]
      });
      let ui;
      try {
        ui = await openConsole(browser, {
          existing: action === "RecordCall", action,
          result, uncertain: result === "uncertain"
        });
        const { page, requests } = ui;
        if (action === "CreateCandidate") {
          await page.locator("#open-create-candidate").click();
          await page.locator("#candidate-name").fill(" Synthetic New Candidate ");
          await page.locator("#candidate-email").fill("new@example.invalid");
          await page.locator("#candidate-phone").fill("  000-000  ");
          await page.locator("#candidate-cv-url").fill("https://example.invalid/cv");
          await page.locator("#create-button").click();
        } else {
          await page.locator("#candidate-rows tr.candidate-row").first().waitFor();
          await page.locator("#candidate-rows tr.candidate-row").first().focus();
          await page.keyboard.press("Enter");
          await page.locator("#call-entry-panel").waitFor({ state: "visible" });
          await page.locator("#call-outcome").selectOption("100010001");
          await page.locator("#call-notes").fill(notes);
          await page.locator("#submit-call").click();
        }
        await waitForRequest(requests);
        const form = action === "CreateCandidate" ? "#candidate-form" : "#call-form";
        await page.locator(form).evaluate((element) => element.requestSubmit());
        assert.equal(requests.length, 1);
        const expected = action === "CreateCandidate" ? {
          CandidateName: "Synthetic New Candidate", CandidateEmail: "new@example.invalid",
          CandidatePhone: "000-000", CandidateCvUrl: "https://example.invalid/cv",
          ActionType: action, CorrelationId: "eeeeeeee-eeee-4eee-8eee-000000000001"
        } : {
          CandidateId: candidateId, ExpectedStatus: 100010000, CallOutcome: 100010001,
          ContactedAt: now, Notes: notes, ActionType: action,
          CorrelationId: "eeeeeeee-eeee-4eee-8eee-000000000001"
        };
        assert.deepEqual(requests[0], expected);
        ui.release();
        if (result === "uncertain") {
          await page.locator("#notice").getByText(action === "CreateCandidate"
            ? /uncertain|may have been submitted/i
            : /Call persistence could not be confirmed/i).waitFor();
          assert.equal(await page.locator(action === "CreateCandidate" ? "#create-button" : "#submit-call").isDisabled(), true);
          await page.locator(form).evaluate((element) => element.requestSubmit());
          assert.equal(requests.length, 1);
          assert.equal(await page.locator(action === "CreateCandidate" ? "#candidate-name" : "#call-notes").inputValue(),
            action === "CreateCandidate" ? " Synthetic New Candidate " : notes);
          assert.deepEqual(await page.evaluate(() => window.__dialogs), []);
        } else if (action === "CreateCandidate") {
          await page.locator("#notice").getByText(/created successfully/).waitFor();
          assert.equal(await page.locator("#candidate-create-panel").isVisible(), false);
        } else {
          await page.waitForFunction(() => window.__dialogs.length === 1);
          assert.deepEqual(await page.evaluate(() => window.__dialogs), ["Call saved successfully."]);
          assert.equal(await page.locator("#call-notes").inputValue(), "");
        }
        assert.equal(requests.length, 1);
        assert.deepEqual(ui.unexpected, []);
      } finally {
        if (ui) { ui.release(); await ui.context.close(); }
        await browser.close();
      }
    });
  }
}
