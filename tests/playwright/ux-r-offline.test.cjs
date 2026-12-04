"use strict";

// Run with Playwright available on NODE_PATH and Chromium at /usr/bin/chromium:
// TMPDIR=/tmp node --test tests/playwright/ux-r-offline.test.cjs
// Browser responses and Xrm are synthetic; this is not tenant or authorization acceptance.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const { chromium } = require("playwright");

const resources = path.join(__dirname, "../../solutions/CandidateConsole/WebResources/os_/bso");
const origin = "https://console.example.invalid";
const candidateId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const organizationId = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
const actorId = "cccccccc-cccc-4ccc-8ccc-cccccccccccc";
const candidate = {
  os_sr_candid: candidateId,
  os_sr_cand_cnum: "CAND-SYNTHETIC",
  os_sr_cand_nm: "Synthetic Candidate",
  os_sr_cand_eml: "candidate@example.invalid",
  os_sr_cand_stat: 100010000,
  createdon: "2026-01-01T00:00:00Z"
};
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

function platformScript() {
  return `
    const metadata = ${JSON.stringify(metadata)};
    const candidate = ${JSON.stringify(candidate)};
    window.__syntheticReads = [];
    const context = {
      getClientUrl: () => ${JSON.stringify(origin)},
      organizationSettings: { organizationId: ${JSON.stringify(organizationId)} },
      userSettings: { userId: ${JSON.stringify(actorId)} }
    };
    window.GetGlobalContext = () => context;
    window.Xrm = {
      Utility: {
        getGlobalContext: () => context,
        getEntityMetadata: async (name) => {
          window.__syntheticReads.push("metadata:" + name);
          if (!metadata[name]) throw new Error("UNEXPECTED_METADATA");
          const [PrimaryIdAttribute, PrimaryNameAttribute, EntitySetName] = metadata[name];
          return { PrimaryIdAttribute, PrimaryNameAttribute, EntitySetName };
        }
      },
      WebApi: {
        retrieveRecord: async (name, id) => {
          window.__syntheticReads.push("record:" + name);
          if (name !== "os_sr_cand" || id !== candidate.os_sr_candid)
            throw new Error("UNEXPECTED_RECORD_READ");
          return { ...candidate };
        },
        retrieveMultipleRecords: async (name) => {
          window.__syntheticReads.push("list:" + name);
          if (!metadata[name] || name === "os_sr_cand") throw new Error("UNEXPECTED_LIST_READ");
          return { entities: [] };
        }
      }
    };`;
}

function environmentScript() {
  return `Object.defineProperty(window, "BsoRsCandidateConsoleConfiguration", {
    value: Object.freeze(${JSON.stringify({
      mode: "PROD", environmentId: actorId, organizationId, organizationUrl: origin,
      candidateCoreEnabled: true, syntheticDataOnly: false,
      candidateOperationMode: "BsoSynthetic", normalModeEnabled: false,
      devDirectWriteFallbackEnabled: false, diagnosticsMode: "OFF"
    })})
  });`;
}

async function openOfflineConsole(browser, viewport, configured = true) {
  const context = await browser.newContext({
    viewport, serviceWorkers: "block", reducedMotion: "reduce"
  });
  const unexpected = [];
  const dataRequests = [];
  await context.route("**/*", async (route) => {
    const request = route.request();
    const url = new URL(request.url());
    if (url.origin !== origin || request.method() !== "GET") {
      unexpected.push(`${request.method()} ${url.origin}${url.pathname}`);
      return route.abort();
    }
    if (url.pathname === "/api/data/v9.2/os_sr_cands") {
      dataRequests.push(url.pathname);
      return route.fulfill({ json: { value: [candidate], "@odata.count": 1 } });
    }
    if (url.pathname === "/ClientGlobalContext.js.aspx") {
      return route.fulfill({ contentType: "application/javascript", body: platformScript() });
    }
    const filename = path.posix.basename(url.pathname);
    const allowed = new Set(["candidate-console.html", "candidate-console.css",
      "candidate-console-environment.js", "candidate-console-policy.js", "candidate-console.js"]);
    if (!url.pathname.startsWith("/os_/bso/") || !allowed.has(filename)) {
      unexpected.push(`${request.method()} ${url.origin}${url.pathname}`);
      return route.abort();
    }
    const body = filename === "candidate-console-environment.js" && configured
      ? environmentScript() : fs.readFileSync(path.join(resources, filename));
    const contentType = filename.endsWith(".html") ? "text/html"
      : filename.endsWith(".css") ? "text/css" : "application/javascript";
    return route.fulfill({ status: 200, contentType, body });
  });
  await context.setOffline(true);
  const page = await context.newPage();
  await page.goto(`${origin}/os_/bso/candidate-console.html`, { waitUntil: "load" });
  return { context, page, unexpected, dataRequests };
}

test("actual Console runs offline with responsive list, keyboard detail and create navigation", async (t) => {
  const browser = await chromium.launch({
    executablePath: "/usr/bin/chromium", headless: true,
    args: ["--disable-background-networking"]
  });
  try {
    for (const width of [320, 390, 768, 1024, 1440, 1920]) {
      await t.test(`${width}px viewport`, async () => {
        const { context, page, unexpected, dataRequests } = await openOfflineConsole(browser, { width, height: 900 });
        try {
          const row = page.locator("#candidate-rows tr.candidate-row");
          await row.waitFor();
          assert.match(await row.textContent(), /Synthetic Candidate/);
          assert.equal(await page.locator("#open-create-candidate").isEnabled(), true);
          await row.focus();
          await page.keyboard.press("Enter");
          await page.locator("#detail-panel").waitFor({ state: "visible" });
          await page.locator("#candidate-details").getByText("Synthetic Candidate").waitFor();
          assert.equal(await page.locator("#call-entry-panel").isVisible(), true);
          assert.match(await page.locator("#call-history-rows").textContent(), /No call history/);
          assert.match(await page.locator("#status-history-rows").textContent(), /No status history/);
          const layout = await page.evaluate(() => ({
            viewport: document.documentElement.clientWidth,
            document: document.documentElement.scrollWidth,
            table: document.querySelector(".table-wrap").scrollWidth,
            tableViewport: document.querySelector(".table-wrap").clientWidth,
            gridColumns: getComputedStyle(document.querySelector("#candidate-browse-view")).gridTemplateColumns
          }));
          assert.ok(layout.document <= layout.viewport + 1, `document overflow at ${width}px`);
          assert.ok(layout.table >= layout.tableViewport);
          if (width <= 390) assert.ok(layout.table > layout.tableViewport, "mobile table scrolls within its container");
          if (width >= 1440) assert.equal(layout.gridColumns.split(" ").length, 2, "desktop detail is alongside list");
          await page.locator("#close-detail").click();
          assert.equal(await page.locator("#detail-panel").isVisible(), false);
          await page.locator("#open-create-candidate").click();
          assert.equal(await page.locator("#candidate-create-panel").isVisible(), true);
          assert.equal(await page.locator("#candidate-browse-view").isVisible(), false);
          await page.locator("#candidate-name").fill("Synthetic Draft");
          await page.locator("#close-create-candidate").click();
          assert.equal(await page.locator("#candidate-create-panel").isVisible(), false);
          assert.equal(await page.locator("#candidate-name").inputValue(), "");
          assert.equal(await page.locator("#candidate-browse-view").isVisible(), true);
          assert.ok(dataRequests.length > 0, "list uses the intercepted synthetic response");
          assert.ok((await page.evaluate(() => window.__syntheticReads)).includes("record:os_sr_cand"));
          assert.deepEqual(unexpected, []);
        } finally {
          await context.close();
        }
      });
    }
  } finally {
    await browser.close();
  }
});

test("actual unconfigured Console fails closed without data requests", async () => {
  const browser = await chromium.launch({
    executablePath: "/usr/bin/chromium", headless: true,
    args: ["--disable-background-networking"]
  });
  try {
    const { context, page, unexpected, dataRequests } = await openOfflineConsole(browser, { width: 390, height: 900 }, false);
    try {
      await page.locator("#notice").getByText("BLOCK_UNRECOGNIZED_ENVIRONMENT", { exact: true }).waitFor();
      assert.equal(await page.locator("#open-create-candidate").isEnabled(), false);
      assert.match(await page.locator("#candidate-rows").textContent(), /Candidate data is unavailable/);
      assert.deepEqual(dataRequests, []);
      assert.deepEqual(await page.evaluate(() => window.__syntheticReads), []);
      assert.deepEqual(unexpected, []);
    } finally {
      await context.close();
    }
  } finally {
    await browser.close();
  }
});
