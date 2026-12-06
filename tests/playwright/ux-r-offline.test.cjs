"use strict";

// Run with Playwright available on NODE_PATH and Chromium at /usr/bin/chromium:
// NODE_PATH=<playwright-module-directory> node --test tests/playwright/ux-r-offline.test.cjs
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
const candidates = Array.from({ length: 23 }, (_, index) => index === 0 ? candidate : ({
  ...candidate,
  os_sr_candid: `${String(index).padStart(8, "0")}-aaaa-4aaa-8aaa-aaaaaaaaaaaa`,
  os_sr_cand_cnum: `CAND-SYNTHETIC-${String(index + 1).padStart(2, "0")}`,
  os_sr_cand_nm: index === 11 ? "Synthetic O'Brien" : `Synthetic Candidate ${index + 1}`,
  os_sr_cand_eml: `candidate${index + 1}@example.invalid`,
  os_sr_cand_stat: index === 21 ? 100010004 : 100010000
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

function platformScript() {
  return `
    const metadata = ${JSON.stringify(metadata)};
    const candidates = ${JSON.stringify(candidates)};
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
          const candidate = candidates.find(row => row.os_sr_candid === id);
          if (name !== "os_sr_cand" || !candidate)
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

async function openOfflineConsole(browser, viewport, configured = true, options = {}) {
  const context = await browser.newContext({
    viewport, serviceWorkers: "block", reducedMotion: "reduce"
  });
  const unexpected = [];
  const dataRequests = [];
  const continuations = new Map();
  await context.route("**/*", async (route) => {
    const request = route.request();
    const url = new URL(request.url());
    if (url.origin !== origin || request.method() !== "GET") {
      unexpected.push(`${request.method()} ${url.origin}${url.pathname}`);
      return route.abort();
    }
    if (url.pathname === "/api/data/v9.2/os_sr_cands") {
      dataRequests.push(url.toString());
      if (!options.paginated) {
        return route.fulfill({ json: { value: [candidate], "@odata.count": 1 } });
      }
      const params = url.searchParams;
      const keys = [...params.keys()];
      const allowedKeys = ["$select", "$orderby", "$count", "$filter", "$skiptoken"];
      const filter = params.get("$filter") || "";
      const search = filter.match(/^\(contains\(os_sr_cand_cnum,'((?:[^']|'')*)'\) or contains\(os_sr_cand_nm,'\1'\) or contains\(os_sr_cand_eml,'\1'\)\)(?: and |$)/);
      const active = "os_sr_cand_stat ne 100010004 and os_sr_cand_stat ne 100010005";
      const expectedFilter = [search && search[0].replace(/ and $/, ""), filter.includes(active) && active]
        .filter(Boolean).join(" and ");
      const token = params.get("$skiptoken");
      const previous = token && continuations.get(token);
      if (keys.some(key => !allowedKeys.includes(key)) || new Set(keys).size !== keys.length ||
          !params.get("$select") || params.get("$orderby") !== "createdon desc,os_sr_candid asc" ||
          params.get("$count") !== "true" || filter !== expectedFilter ||
          request.headers().prefer !== "odata.maxpagesize=10" ||
          (token && (!previous || previous.filter !== filter))) {
        unexpected.push(`INVALID_SYNTHETIC_LIST_REQUEST ${url.pathname}`);
        return route.abort();
      }
      const term = search ? search[1].replace(/''/g, "'").toLowerCase() : "";
      const rows = candidates.filter(row =>
        (!term || [row.os_sr_cand_cnum, row.os_sr_cand_nm, row.os_sr_cand_eml]
          .some(value => value.toLowerCase().includes(term))) &&
        (!filter.includes(active) || ![100010004, 100010005].includes(row.os_sr_cand_stat)));
      const offset = previous ? previous.offset : 0;
      const response = { value: rows.slice(offset, offset + 10), "@odata.count": rows.length };
      if (offset + 10 < rows.length) {
        const nextToken = `synthetic-${continuations.size + 1}`;
        continuations.set(nextToken, { filter, offset: offset + 10 });
        const next = new URL(url);
        next.searchParams.set("$skiptoken", nextToken);
        response["@odata.nextLink"] = next.toString();
      }
      return route.fulfill({ json: response });
    }
    if (url.pathname === "/host") {
      return route.fulfill({ contentType: "text/html", body:
        '<button id="before">Before console</button><iframe title="Candidate Management" src="/os_/bso/candidate-console.html" style="border:0;width:100%;height:800px"></iframe><button id="after">After console</button>' });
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
  await page.goto(`${origin}${options.iframe ? "/host" : "/os_/bso/candidate-console.html"}`, { waitUntil: "load" });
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
          await page.locator(".workspace-history summary").click();
          assert.match(await page.locator("#call-history-rows").textContent(), /No call history/);
          assert.match(await page.locator("#status-history-rows").textContent(), /No status history/);
          const layout = await page.evaluate(() => ({
            viewport: document.documentElement.clientWidth,
            document: document.documentElement.scrollWidth,
            listHidden: document.querySelector("#candidate-list-panel").hidden,
            gridColumns: getComputedStyle(document.querySelector(".workspace-grid")).gridTemplateColumns
          }));
          assert.ok(layout.document <= layout.viewport + 1, `document overflow at ${width}px`);
          assert.equal(layout.listHidden, true);
          if (width >= 1440) assert.equal(layout.gridColumns.split(" ").length, 3, "desktop workspace has three columns");
          await page.locator("#close-detail").click();
          assert.equal(await page.locator("#detail-panel").isVisible(), false);
          const table = await page.locator("#candidate-list-panel .table-wrap").evaluate(el =>
            ({ width: el.scrollWidth, viewport: el.clientWidth }));
          assert.ok(table.width >= table.viewport);
          if (width <= 390) assert.ok(table.width > table.viewport, "mobile table scrolls within its container");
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

test("synthetic server pagination, search and status filter follow actual Console requests", async () => {
  const browser = await chromium.launch({
    executablePath: "/usr/bin/chromium", headless: true,
    args: ["--disable-background-networking"]
  });
  try {
    const { context, page, unexpected, dataRequests } = await openOfflineConsole(
      browser, { width: 1024, height: 900 }, true, { paginated: true });
    try {
      const info = page.locator("#candidate-page-info");
      const rows = page.locator("#candidate-rows tr.candidate-row");
      const next = page.getByRole("button", { name: "Next", exact: true });
      const previous = page.getByRole("button", { name: "Previous", exact: true });
      const waitInfo = text => page.waitForFunction(
        expected => document.querySelector("#candidate-page-info").textContent === expected, text);
      await waitInfo("Page 1 of 3 (23 candidates)");
      assert.equal(await rows.count(), 10);
      assert.equal(await previous.isDisabled(), true);
      assert.equal(await next.isEnabled(), true);
      assert.match(await rows.first().textContent(), /CAND-SYNTHETIC/);
      await next.click();
      await waitInfo("Page 2 of 3 (23 candidates)");
      await rows.first().getByText("CAND-SYNTHETIC-11", { exact: true }).waitFor();
      assert.equal(await rows.count(), 10);
      assert.match(await rows.first().textContent(), /CAND-SYNTHETIC-11/);
      await next.click();
      await waitInfo("Page 3 of 3 (23 candidates)");
      await rows.first().getByText("CAND-SYNTHETIC-21", { exact: true }).waitFor();
      assert.equal(await rows.count(), 3);
      assert.match(await rows.first().textContent(), /CAND-SYNTHETIC-21/);
      assert.equal(await next.isDisabled(), true);
      await previous.click();
      await waitInfo("Page 2 of 3 (23 candidates)");
      await rows.first().getByText("CAND-SYNTHETIC-11", { exact: true }).waitFor();
      assert.match(await rows.first().textContent(), /CAND-SYNTHETIC-11/);
      assert.ok(new URL(dataRequests.at(-1)).searchParams.has("$skiptoken"));

      const search = page.getByRole("searchbox", { name: "Search Candidate Number, Name, or Email" });
      await search.fill("O'Brien");
      await waitInfo("Page 1 of 1 (1 candidates)");
      assert.equal(await rows.count(), 1);
      assert.match(await rows.first().textContent(), /Synthetic O'Brien/);
      const searchUrl = new URL(dataRequests.at(-1));
      assert.match(searchUrl.searchParams.get("$filter"), /O''Brien/);
      assert.equal(searchUrl.searchParams.has("$skiptoken"), false);
      assert.equal(await previous.isDisabled(), true);
      assert.equal(await next.isDisabled(), true);

      await search.fill("does-not-exist");
      await waitInfo("0 candidates");
      assert.equal(await rows.count(), 0);
      assert.match(await page.locator("#candidate-rows").textContent(), /No candidates match/);
      await search.fill("");
      await waitInfo("Page 1 of 3 (23 candidates)");
      await page.getByRole("combobox", { name: "Candidate filter" }).selectOption("active");
      await waitInfo("Page 1 of 3 (22 candidates)");
      assert.match(new URL(dataRequests.at(-1)).searchParams.get("$filter"), /os_sr_cand_stat ne 100010004/);
      assert.equal(new URL(dataRequests.at(-1)).searchParams.has("$skiptoken"), false);
      assert.deepEqual(unexpected, []);
    } finally {
      await context.close();
    }
  } finally {
    await browser.close();
  }
});

test("iframe keyboard navigation exposes accessible controls and restores focus at each width", async (t) => {
  const browser = await chromium.launch({
    executablePath: "/usr/bin/chromium", headless: true,
    args: ["--disable-background-networking"]
  });
  try {
    for (const width of [320, 390, 768, 1024, 1440, 1920]) {
      await t.test(`${width}px iframe`, async () => {
        const { context, page, unexpected } = await openOfflineConsole(
          browser, { width, height: 900 }, true, { iframe: true });
        try {
          const frame = page.frameLocator('iframe[title="Candidate Management"]');
          const row = frame.locator("#candidate-rows tr.candidate-row");
          await row.waitFor();
          assert.equal(await page.getByTitle("Candidate Management").count(), 1);
          assert.equal(await frame.getByRole("searchbox", { name: "Search Candidate Number, Name, or Email" }).count(), 1);
          assert.equal(await frame.getByRole("navigation", { name: "Candidate list pages" }).count(), 1);
          await page.locator("#before").focus();
          await page.keyboard.press("Tab");
          assert.equal(await page.evaluate(() => document.activeElement.tagName), "IFRAME");
          assert.equal(await frame.locator("#open-create-candidate").evaluate(el => el === document.activeElement), true);
          await page.keyboard.press("Enter");
          assert.equal(await frame.locator("#candidate-name").evaluate(el => el === document.activeElement), true);
          assert.equal(await frame.getByRole("textbox", { name: "Candidate Name" }).count(), 1);
          await frame.locator("#close-create-candidate").focus();
          await page.keyboard.press("Enter");
          assert.equal(await frame.locator("#open-create-candidate").evaluate(el => el === document.activeElement), true);

          await frame.locator("#candidate-search").focus();
          for (let i = 0; i < 8 && !(await row.evaluate(el => el === document.activeElement)); i++) {
            await page.keyboard.press("Tab");
          }
          assert.equal(await row.evaluate(el => el === document.activeElement), true, "Tab reaches candidate row");
          await page.keyboard.press("Space");
          await frame.locator("#detail-panel").waitFor({ state: "visible" });
          await frame.getByRole("heading", { name: "Synthetic Candidate", exact: true }).waitFor();
          await frame.locator("#close-detail").focus();
          await page.keyboard.press("Enter");
          await frame.locator("#detail-panel").waitFor({ state: "hidden" });
          assert.equal(await row.evaluate(el => el === document.activeElement), true, "Close returns focus to selected row");
          const layout = await frame.locator("html").evaluate(el => ({
            viewport: el.clientWidth, document: el.scrollWidth
          }));
          assert.ok(layout.document <= layout.viewport + 1, `iframe document overflow at ${width}px`);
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
