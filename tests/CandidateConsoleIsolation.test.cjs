"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");
const { createSimulatedIsolatedPolicy } = require(".\\helpers\\AvailabilityConsoleHarness.cjs");
const { createServer, matchesFilter } = require(".\\CandidateConsoleServerFixture.cjs");

const root = path.join(__dirname, "..", "solutions", "CandidateConsole", "WebResources", "os_", "bso");
const policySource = fs.readFileSync(path.join(root, "candidate-console-policy.js"), "utf8");
const consoleSource = fs.readFileSync(path.join(root, "candidate-console.js"), "utf8")
  .replace(/    referenceMode = "NORMAL";\r?\n    environmentPolicy = resolveEnvironmentPolicy\(referenceMode\);/,
    '    referenceMode = window.__testReferenceMode || "NORMAL";\n    environmentPolicy = resolveEnvironmentPolicy(referenceMode);')
  .replace('  document.addEventListener("DOMContentLoaded", initialize);', `
  window.__testConsole = {
    isCandidateCoreEnabled, isDevFallbackEnabled, refreshCandidates, openCandidate, getLookupName, loadLookupOptions,
    getActiveReference, resolveCreatedCandidate, renderCallHistory, renderStatusHistory,
    renderSchedulingDetails, findRound1Schedules, retrieveCandidateRecord, retrieveInterviewRecord,
    createCandidateThroughCore,
    invokeCandidateCore, getTestState: () => JSON.parse(JSON.stringify({
      referenceMode, workspaceReady, referencesReady, environmentPolicy
    }))
  };
  document.addEventListener("DOMContentLoaded", initialize);`);

const id = "11111111-1111-4111-8111-111111111111";
const orgId = "22222222-2222-4222-8222-222222222222";
const orgUrl = "https://synthetic-console.invalid";
const guid = (digit) => `${digit.repeat(8)}-${digit.repeat(4)}-4${digit.repeat(3)}-8${digit.repeat(3)}-${digit.repeat(12)}`;
const referenceNames = Object.freeze({
  os_sr_pos: "os_sr_pos_ttl",
  os_sr_csrc: "os_sr_csrc_nm",
  os_sr_ta: "os_sr_ta_nm",
  os_sr_loc: "os_sr_loc_nm"
});

class Element {
  constructor() {
    this.value = "";
    this.textContent = "";
    this.disabled = false;
    this.hidden = false;
    this.checked = false;
    this.dataset = {};
    this.style = {};
    this.children = [];
    this.listeners = {};
    this.classList = { add() {}, remove() {}, toggle() {} };
  }
  addEventListener(name, handler) { this.listeners[name] = handler; }
  append(...children) { this.children.push(...children); }
  appendChild(child) { this.children.push(child); return child; }
  replaceChildren(...children) { this.children = children; }
  setAttribute(name, value) { this[name] = value; }
  removeAttribute(name) { delete this[name]; }
  reportValidity() { return true; }
  requestSubmit() {}
  focus() {}
  reset() {}
  scrollIntoView() {}
}

async function createConsole({ mode = "DEV", syntheticDataOnly = true, fixtures = {},
  configuration = {}, serverOptions = {}, simulatedIsolation = false, verifier,
  coreFetch, missingPolicy = false, beforeInitialize, testReferenceMode = "CONFIGURED" } = {}) {
  const server = createServer(fixtures, { organizationUrl: orgUrl, ...serverOptions });
  const elements = new Map();
  const element = (name) => {
    if (!elements.has(name)) {
      const value = new Element();
      value.id = name;
      if (name === "create-button") value.disabled = true;
      elements.set(name, value);
    }
    return elements.get(name);
  };
  const actionButton = new Element();
  const workflowLabel = new Element();
  const document = {
    listeners: {},
    getElementById: element,
    createElement: () => new Element(),
    querySelectorAll: (selector) => selector === "button[data-action]"
      ? [actionButton, element("create-button")] : selector === "[data-workflow-label]" ? [workflowLabel] : [],
    addEventListener(name, handler) { this.listeners[name] = handler; }
  };
  let expiryCallback;
  const window = {
    crypto: require("node:crypto").webcrypto,
    setTimeout: (callback) => { expiryCallback = callback; return 1; },
    clearTimeout() {},
    BsoRsCandidateConsoleConfiguration: {
      mode, syntheticDataOnly, environmentId: id, organizationId: orgId, organizationUrl: orgUrl,
      candidateCoreEnabled: true, normalModeEnabled: false,
      devDirectWriteFallbackEnabled: true, diagnosticsMode: "OFF",
      ...configuration
    },
    Xrm: {
      WebApi: server.api,
      Utility: {
        getGlobalContext: () => ({
          getClientUrl: () => orgUrl,
          organizationSettings: { organizationId: orgId },
          userSettings: { userId: guid("3") }
        }),
        getEntityMetadata: async (name) => ({
          PrimaryIdAttribute: `${name}id`,
          PrimaryNameAttribute: referenceNames[name] || `${name}_nm`,
          EntitySetName: name === "os_sr_pos" ? "os_sr_poses" : `${name}s`
        })
      }
    }
  };
  if (testReferenceMode !== null) window.__testReferenceMode = testReferenceMode;
  const fetchCalls = [];
  const candidateListCalls = [];
  if (verifier) window.fetch = verifier;
  const context = vm.createContext({
    window, document, URL, URLSearchParams, crypto: window.crypto,
    fetch: async (...args) => {
      const request = args[1] || {};
      if (request.method === "GET") {
        candidateListCalls.push(args);
        return server.fetchCandidateList(...args);
      }
      fetchCalls.push(args);
      if (coreFetch) return coreFetch(...args);
      return { ok: true, text: async () => JSON.stringify({ ResultCode: "Applied" }) };
    }
  });
  if (simulatedIsolation) {
    const scope = {
      scopeId: id, candidateId: id, positionId: guid("6"), sourceId: guid("6"),
      taId: guid("6"), locationId: guid("6"), calendarEnabled: false
    };
    window.BsoRsCandidateConsolePolicy = {
      ...createSimulatedIsolatedPolicy(),
      getSyntheticScope: () => scope,
      syntheticCandidateFilter: (navigation = "") => {
        const path = navigation ? `${navigation}/` : "";
        return `${path}os_sr_candid eq ${scope.candidateId} and ` +
          `startswith(${path}os_sr_cand_nm,'[[]SYNTHETIC-E2E]') and ` +
          `endswith(${path}os_sr_cand_eml,'.invalid')`;
      },
      syntheticReferenceFilter: (nameAttribute, navigation = "") => {
        const binding = {
          os_sr_pos_ttl: ["os_sr_posid", "positionId"], os_sr_csrc_nm: ["os_sr_csrcid", "sourceId"],
          os_sr_ta_nm: ["os_sr_taid", "taId"], os_sr_loc_nm: ["os_sr_locid", "locationId"]
        }[nameAttribute];
        assert.ok(binding, `Unexpected synthetic reference attribute: ${nameAttribute}`);
        const path = navigation ? `${navigation}/` : "";
        return `${path}${binding[0]} eq ${scope[binding[1]]} and ` +
          `startswith(${path}${nameAttribute},'[[]DEV]')`;
      }
    };
  } else if (!missingPolicy) vm.runInContext(policySource, context);
  vm.runInContext(consoleSource, context);
  if (beforeInitialize) beforeInitialize({ element, server });
  await document.listeners.DOMContentLoaded();
  return { server, element, hasElement: (name) => elements.has(name), actionButton, workflowLabel, fetchCalls, methods: window.__testConsole,
    candidateListCalls, expireProof: () => expiryCallback() };
}

async function createConsoleWithDeferredCandidates(options) {
  const fixtures = options.fixtures;
  const candidateRows = fixtures.os_sr_cand;
  fixtures.os_sr_cand = [];
  try {
    const ui = await createConsole(options);
    fixtures.os_sr_cand = candidateRows;
    return ui;
  } catch (error) {
    fixtures.os_sr_cand = candidateRows;
    throw error;
  }
}

function singleUserDevContract() {
  return {
    version: 4, boundary: "SingleUserDevCandidateCoreApi", mode: "SingleUserDev",
    nativeWritesDenied: false, scopedReads: true, globalGuardsRequired: false,
    readback: "CallerOwnedScope", organizationId: orgId, environmentId: id, actorId: guid("3"),
    scopeId: guid("4"), candidateId: guid("4"), positionId: guid("5"), sourceId: guid("6"),
    taId: guid("7"), locationId: guid("8"), validUntil: new Date(Date.now() + 60000).toISOString(),
    calendarEnabled: false
  };
}

function scopedReadFixture(table, proof) {
  const rows = {
    os_sr_cand: [{
      __logicalName: "os_sr_cand", os_sr_candid: proof.candidateId,
      os_sr_cand_nm: "[SYNTHETIC-E2E] Scoped fixture", os_sr_cand_eml: "scoped@example.invalid",
      os_sr_cand_stat: "100010000", os_sr_cand_cnum: "CAND-SYNTHETIC",
      os_sr_cand_pos: proof.positionId, os_sr_cand_csrc: proof.sourceId,
      os_sr_cand_ta: proof.taId, ownerid: guid("3")
    }],
    os_sr_pos: [{ __logicalName: "os_sr_pos", os_sr_posid: proof.positionId,
      os_sr_pos_ttl: "[DEV] Software Engineer", statecode: "0" }],
    os_sr_csrc: [{ __logicalName: "os_sr_csrc", os_sr_csrcid: proof.sourceId,
      os_sr_csrc_nm: "[DEV] Internal Test Source", statecode: "0" }],
    os_sr_ta: [{ __logicalName: "os_sr_ta", os_sr_taid: proof.taId,
      os_sr_ta_nm: "[DEV] Synthetic Interviewer", statecode: "0" }],
    os_sr_loc: [{ __logicalName: "os_sr_loc", os_sr_locid: proof.locationId,
      os_sr_loc_nm: "[DEV] Test Location", statecode: "0" }],
    os_sr_call: [],
    os_sr_csh: [],
    os_sr_intv: []
  };
  return JSON.stringify(rows[table] || []);
}

function singleUserDevVerifier(proof, requests) {
  return async (_url, request) => {
    const body = JSON.parse(request.body);
    requests.push(body);
    assert.equal(body.ActionType, "VerifySingleUserDev");
    assert.deepEqual(Object.keys(body).sort(), ["ActionType", "CorrelationId"]);
    return { ok: true, json: async () => ({
      ResultCode: "SingleUserDevVerified",
      IsolationContract: JSON.stringify(proof)
    }) };
  };
}

test("Create is disabled in HTML even when scripts never load", () => {
  const html = fs.readFileSync(path.join(root, "candidate-console.html"), "utf8");
  assert.match(html, /<button\b(?=[^>]*\bid="create-button")(?=[^>]*\bdisabled(?:\s|>))[^>]*>/);
});

test("Create stays disabled while server verification is pending", async () => {
  let element;
  const ui = await createConsole({
    beforeInitialize: (context) => { element = context.element; },
    verifier: async () => {
      assert.equal(element("create-button").disabled, true);
      return { ok: false };
    }
  });
  assert.equal(ui.element("create-button").disabled, true);
  assert.deepEqual(ui.server.requests, []);
});

test("missing policy leaves Create disabled and performs no data access", async () => {
  const ui = await createConsole({ missingPolicy: true });
  assert.equal(ui.element("create-button").disabled, true);
  assert.deepEqual(ui.server.requests, []);
  assert.deepEqual(ui.fetchCalls, []);
});

test("a server owner rejection is specific and prevents all Candidate reads", async () => {
  const ui = await createConsole({
    configuration: {
      candidateOperationMode: "SingleUserDev",
      devDirectWriteFallbackEnabled: false
    },
    verifier: async () => ({
      ok: false,
      json: async () => ({ error: { code: "0x80040265", message: "SYNTHETIC_OWNER_REJECTED" } })
    })
  });

  assert.match(ui.element("notice").textContent, /SYNTHETIC_OWNER_REJECTED/);
  assert.equal(ui.element("workflow-path-badge").textContent, "SYNTHETIC QUERY BLOCKED");
  assert.deepEqual(ui.fetchCalls, []);
});

test("a successful API operation response is not a server isolation proof", async () => {
  const ui = await createConsole({
    verifier: async () => ({ ok: true, json: async () => ({ ResultCode: "Applied" }) })
  });
  assert.equal(ui.element("create-button").disabled, true);
  assert.deepEqual(ui.server.requests, []);
  assert.deepEqual(ui.fetchCalls, []);
});

test("initialization failure cannot re-enable Create after a simulated valid proof", async () => {
  const ui = await createConsole({
    simulatedIsolation: true,
    serverOptions: { fail: () => new Error("SYNTHETIC_FIXTURE_READ_FAILED") }
  });
  assert.equal(ui.element("create-button").disabled, true);
  assert.deepEqual(ui.fetchCalls, []);
});

test("real Console policy consumes a verifier before references/list reads and scopes subsequent writes", async () => {
  let verified = false;
  let deny = false;
  const ui = await createConsole({
    verifier: async (_url, request) => {
      const body = JSON.parse(request.body);
      assert.equal(body.ActionType, "VerifySyntheticIsolation");
      assert.match(body.CorrelationId, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
      if (deny) return { ok: false };
      verified = true;
      return {
        ok: true, json: async () => ({
          ResultCode: "SyntheticIsolationVerified", IsolationContract: JSON.stringify({
            version: 2, boundary: "ScopedCandidateCoreApi", nativeWritesDenied: true,
            readback: "CallerOwnedScope", organizationId: orgId, environmentId: id, actorId: guid("3"),
            scopeId: guid("4"), candidateId: guid("4"), positionId: guid("5"), sourceId: guid("6"),
            taId: guid("7"), locationId: guid("8"), validUntil: new Date(Date.now() + 60000).toISOString(),
            calendarEnabled: false
          })
        })
      };
    }
  });
  assert.equal(verified, true);
  assert.equal(ui.methods.isCandidateCoreEnabled(), true);
  assert.equal(ui.element("create-button").disabled, false);
  await ui.methods.invokeCandidateCore("RecordCall", { CandidateId: guid("4") }, guid("9"));
  const mutation = JSON.parse(ui.fetchCalls.at(-1)[1].body);
  assert.equal(mutation.SyntheticScopeId, guid("4"));
  assert.equal(mutation.CorrelationId, guid("9"));
  ui.expireProof();
  assert.equal(ui.element("create-button").disabled, true);
  const reads = ui.server.requests.length;
  await assert.rejects(ui.methods.refreshCandidates(), /CONSOLE_DATA_ACCESS_BLOCKED/);
  assert.equal(ui.server.requests.length, reads);
  const dispatches = ui.fetchCalls.length;
  deny = true;
  await assert.rejects(ui.methods.invokeCandidateCore("RecordCall", { CandidateId: guid("4") }, guid("9")),
    /SYNTHETIC_VERIFIER_UNAVAILABLE/);
  assert.equal(ui.fetchCalls.length, dispatches);
  assert.equal(ui.element("create-button").disabled, true);
});

test("SingleUserDev reads route through fixed scoped API actions and never use direct Web API queries", async () => {
  const proof = singleUserDevContract();
  const verifierRequests = [];
  const readRequests = [];
  const actions = {
    ReadScopedCandidates: "os_sr_cand",
    ReadScopedPositions: "os_sr_pos",
    ReadScopedSources: "os_sr_csrc",
    ReadScopedTas: "os_sr_ta",
    ReadScopedLocations: "os_sr_loc",
    ReadScopedCalls: "os_sr_call",
    ReadScopedHistory: "os_sr_csh",
    ReadScopedSchedules: "os_sr_intv"
  };
  const ui = await createConsole({
    configuration: { candidateOperationMode: "SingleUserDev", devDirectWriteFallbackEnabled: false },
    verifier: singleUserDevVerifier(proof, verifierRequests),
    coreFetch: async (url, request) => {
      assert.equal(url, "/api/data/v9.2/os_sr_cact");
      assert.equal(request.method, "POST");
      const body = JSON.parse(request.body);
      readRequests.push(body);
      const table = actions[body.ActionType];
      assert.ok(table);
      const scopedData = scopedReadFixture(table, proof);
      const scopedRows = JSON.parse(scopedData);
      return {
        ok: true,
        text: async () => JSON.stringify({
          ResultCode: "ScopedRead",
          ScopedData: scopedData,
          ...(body.ActionType === "ReadScopedCandidates"
            ? { ScopedHasNextPage: false, ScopedTotalCount: scopedRows.length }
            : {})
        })
      };
    }
  });
  assert.equal(ui.methods.isCandidateCoreEnabled(), true, ui.element("notice").textContent);
  assert.equal(ui.element("create-button").disabled, false);
  assert.equal(ui.element("workflow-path-badge").textContent, "CANDIDATE CORE PATH");
  assert.equal(ui.workflowLabel.textContent, "Candidate Core / os_sr_cact");
  assert.equal(ui.server.requests.length, 0);
  assert.equal(verifierRequests.length, 1);
  assert.ok(readRequests.some((request) => request.ActionType === "ReadScopedCandidates"));
  assert.ok(["ReadScopedPositions", "ReadScopedSources", "ReadScopedTas", "ReadScopedLocations"]
    .every((action) => readRequests.some((request) => request.ActionType === action)));

  const candidate = await ui.methods.retrieveCandidateRecord(proof.candidateId);
  assert.equal(candidate.os_sr_candid, proof.candidateId);
  await ui.methods.renderCallHistory(proof.candidateId);
  await ui.methods.renderStatusHistory(proof.candidateId);
  await ui.methods.renderSchedulingDetails(proof.candidateId);
  assert.ok(["ReadScopedCalls", "ReadScopedHistory", "ReadScopedSchedules"]
    .every((action) => readRequests.some((request) => request.ActionType === action)));
  assert.ok(readRequests.every((request) => {
    const baseKeys = ["ActionType", "CorrelationId", "SyntheticScopeId"];
    const candidatePageKeys = [...baseKeys, "CandidatePageNumber", "CandidateSearchText", "CandidateStatusFilter"];
    const candidateRecordKeys = Object.keys(request).sort();
    const readActions = new Set([
      "ReadScopedCandidates", "ReadScopedPositions", "ReadScopedSources", "ReadScopedTas",
      "ReadScopedLocations", "ReadScopedCalls", "ReadScopedHistory", "ReadScopedSchedules"
    ]);
    assert.equal(readActions.has(request.ActionType), true);
    if (request.ActionType !== "ReadScopedCandidates") {
      assert.deepEqual(candidateRecordKeys, [...baseKeys].sort());
    } else {
      const sortedBaseKeys = [...baseKeys].sort();
      const sortedCandidatePageKeys = [...candidatePageKeys].sort();
      if (JSON.stringify(candidateRecordKeys) === JSON.stringify(sortedBaseKeys)) {
        assert.deepEqual(candidateRecordKeys, sortedBaseKeys);
      } else {
        assert.deepEqual(candidateRecordKeys, sortedCandidatePageKeys);
        assert.equal(typeof request.CandidateSearchText, "string");
        assert.equal(request.CandidateSearchText, "");
        assert.equal(typeof request.CandidateStatusFilter, "string");
        assert.equal(request.CandidateStatusFilter, "");
        assert.equal(Number.isSafeInteger(request.CandidatePageNumber), true);
        assert.equal(request.CandidatePageNumber, 1);
      }
    }
    assert.match(request.CorrelationId, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i);
    assert.equal(request.SyntheticScopeId, proof.scopeId);
    return true;
  }));
  assert.equal(ui.server.requests.length, 0);
});

test("verifier denial closes actual Console initialization without business queries or dispatch", async () => {
  const ui = await createConsole({ verifier: async () => ({ ok: false }) });
  assert.equal(ui.methods.isCandidateCoreEnabled(), false);
  assert.equal(ui.element("create-button").disabled, true);
  assert.deepEqual(ui.server.requests, []);
  assert.deepEqual(ui.fetchCalls, []);
});

test("default synthetic DEV initialization never retrieves or displays Candidate rows", async () => {
  const fixture = scopedFixtures();
  const ui = await createConsole({
    fixtures: fixture.fixtures,
    serverOptions: { authorized: fixture.authorized },
    testReferenceMode: null
  });

  assert.equal(ui.methods.getTestState().referenceMode, "NORMAL");
  assert.equal(ui.methods.isCandidateCoreEnabled(), false);
  assert.equal(ui.element("create-button").disabled, true);
  assert.equal(ui.candidateListCalls.length, 0);
  assert.equal(ui.server.requests.some((request) =>
    request.table === "os_sr_cand" && request.transport === "retrieveMultipleRecords"), false);
  assert.doesNotMatch(ui.element("candidate-rows").textContent, /Outside|Synthetic|Candidate One/);
});

test("the SQL-style fixture models literal brackets, case-insensitivity, and URI decoding", () => {
  const name = "[SYNTHETIC-E2E] sample";
  const escaped = "startswith(os_sr_cand_nm,'[[]SYNTHETIC-E2E]')";
  const query = `?$filter=${encodeURIComponent(escaped)}`;
  const decoded = new URLSearchParams(query.slice(1)).get("$filter");
  assert.equal(decoded, escaped);
  assert.equal(matchesFilter({ os_sr_cand_nm: name }, decoded), true);
  assert.equal(matchesFilter({ os_sr_cand_nm: name }, "startswith(os_sr_cand_nm,'[SYNTHETIC-E2E]')"), false);
  assert.equal(matchesFilter({ os_sr_cand_nm: "[synthetic-e2e] sample" }, decoded), true);
  assert.equal(matchesFilter({ os_sr_cand_nm: "[SYNTHETIC-E2E sample" }, decoded), false);
  assert.equal(matchesFilter({ os_sr_cand_eml: "not-an-address.invalid" },
    "endswith(os_sr_cand_eml,'.invalid')"), true);
});

test("a case-insensitive server predicate cannot preserve the existing non-synthetic reference policy", () => {
  const policy = createSimulatedIsolatedPolicy();
  const label = "[dev] synthetic reference";
  assert.equal(policy.allowsReference(label, false), true);
  assert.equal(matchesFilter({ os_sr_ta_nm: label }, policy.syntheticReferenceFilter("os_sr_ta_nm")), true);
});

function scopedFixtures() {
  const correlation = guid("c");
  const candidate = {
    os_sr_candid: id, os_sr_cand_cnum: "SYN-001", os_sr_cand_nm: "[SYNTHETIC-E2E] sample",
    os_sr_cand_eml: "sample@example.invalid", os_sr_cand_corid: correlation, os_sr_cand_stat: 100010000,
    _os_sr_cand_pos_value: guid("6"), _os_sr_cand_csrc_value: guid("6"), _os_sr_cand_ta_value: guid("6")
  };
  const nonMarkerCandidate = { ...candidate, os_sr_candid: orgId, os_sr_cand_nm: "Outside marker" };
  const fixtures = {
    os_sr_cand: [
      candidate,
      nonMarkerCandidate,
      { ...candidate, os_sr_candid: guid("3"), os_sr_cand_eml: "sample@example.test" },
      { ...candidate, os_sr_candid: guid("4") },
      { ...candidate, os_sr_candid: guid("5"), os_sr_cand_nm: "[synthetic-e2e] outside",
        os_sr_cand_eml: "not-an-address.invalid" }
    ]
  };
  for (const table of ["os_sr_pos", "os_sr_csrc", "os_sr_ta", "os_sr_loc"]) {
    const name = referenceNames[table];
    fixtures[table] = [
      {
        [`${table}id`]: guid("6"), [name]: "[DEV] approved fixture", statecode: 0,
        ...(table === "os_sr_loc" ? { os_sr_loc_rmeml: "room@example.invalid" } : {})
      },
      { [`${table}id`]: guid("7"), [name]: "Outside marker", statecode: 0 },
      { [`${table}id`]: guid("8"), [name]: "[DEV] inactive fixture", statecode: 1 },
      { [`${table}id`]: guid("9"), [name]: "[DEV] unapproved fixture", statecode: 0 }
    ];
  }
  for (const row of fixtures.os_sr_cand) {
    row.os_sr_cand_pos = fixtures.os_sr_pos[0];
    row.os_sr_cand_csrc = fixtures.os_sr_csrc[0];
    row.os_sr_cand_ta = fixtures.os_sr_ta[0];
    row["_os_sr_cand_pos_value@OData.Community.Display.V1.FormattedValue"] = "[DEV] approved fixture";
  }
  fixtures.os_sr_cand.push({
    ...candidate, os_sr_candid: guid("e"), _os_sr_cand_pos_value: guid("7"),
    os_sr_cand_pos: fixtures.os_sr_pos[1],
    "_os_sr_cand_pos_value@OData.Community.Display.V1.FormattedValue": "Outside marker"
  }, {
    ...candidate, os_sr_candid: guid("f"), _os_sr_cand_pos_value: guid("9"),
    os_sr_cand_pos: fixtures.os_sr_pos[3],
    "_os_sr_cand_pos_value@OData.Community.Display.V1.FormattedValue": "[DEV] unapproved fixture"
  });
  for (const [table, lookup, navigation] of [
    ["os_sr_call", "_os_sr_call_cand_value", "os_sr_call_cand"],
    ["os_sr_csh", "_os_sr_csh_cand_value", "os_sr_csh_cand"],
    ["os_sr_intv", "_os_sr_intv_cand_value", "os_sr_intv_cand"]
  ]) {
    fixtures[table] = [
      { [`${table}id`]: guid("a"), [lookup]: id, [navigation]: candidate, os_sr_intv_rnd: 100000000 },
      { [`${table}id`]: guid("b"), [lookup]: orgId, [navigation]: nonMarkerCandidate, os_sr_intv_rnd: 100000000 }
    ];
  }
  for (const schedule of fixtures.os_sr_intv) {
    schedule._os_sr_intv_ta_value = guid("6");
    schedule._os_sr_intv_loc_value = guid("6");
  }
  const authorized = (table, row) => {
    const recordId = row[`${table}id`];
    if (table === "os_sr_cand") return [id, orgId, guid("3"), guid("4"), guid("5"), guid("e"), guid("f")].includes(recordId);
    if (["os_sr_pos", "os_sr_csrc", "os_sr_ta", "os_sr_loc"].includes(table)) {
      return [guid("6"), guid("7"), guid("8"), guid("9")].includes(recordId);
    }
    return [guid("a"), guid("b")].includes(recordId);
  };
  return { fixtures, authorized, candidate, correlation };
}

function lastResponse(server, table) {
  return server.responses.filter((response) => response.table === table).at(-1);
}

function expectedSyntheticCandidateFilter() {
  return `os_sr_candid eq ${id} and startswith(os_sr_cand_nm,'[[]SYNTHETIC-E2E]') and ` +
    "endswith(os_sr_cand_eml,'.invalid')";
}

function renderedCandidateNumbers(ui) {
  return ui.element("candidate-rows").children
    .filter((row) => row.className === "candidate-row")
    .map((row) => row.children[0]?.textContent);
}

test("scoped record reads exclude independently readable Candidate and reference rows", async () => {
  const fixture = scopedFixtures();
  const ui = await createConsoleWithDeferredCandidates({
    simulatedIsolation: true, fixtures: fixture.fixtures, configuration: { approvedReferences: [guid("9")] },
    serverOptions: { authorized: fixture.authorized }
  });
  assert.equal(ui.methods.isCandidateCoreEnabled(), true);
  const candidate = await ui.methods.retrieveCandidateRecord(id, "?$select=os_sr_candid,os_sr_cand_nm");
  const candidateResponse = lastResponse(ui.server, "os_sr_cand");
  assert.equal(candidate.os_sr_candid, id);
  assert.deepEqual(candidateResponse.entities.map((row) => row.os_sr_candid), [id]);
  const candidateFilter = new URLSearchParams(candidateResponse.query.slice(1)).get("$filter");
  assert.match(candidateFilter, new RegExp(
    `^os_sr_candid eq ${id} and (?:os_sr_candid eq ${id} and )?startswith\\(os_sr_cand_nm,`));
  assert.match(candidateFilter, /endswith\(os_sr_cand_eml,'.invalid'\)/);
  assert.match(candidateFilter,
    new RegExp(`_os_sr_cand_pos_value eq null or os_sr_cand_pos/os_sr_posid eq ${guid("6")} and startswith\\(os_sr_cand_pos/os_sr_pos_ttl`));
  assert.doesNotMatch(candidateFilter, /os_sr_pos_nm/);
  assert.match(candidateFilter,
    new RegExp(`_os_sr_cand_csrc_value eq null or os_sr_cand_csrc/os_sr_csrcid eq ${guid("6")} and startswith\\(os_sr_cand_csrc/os_sr_csrc_nm`));
  assert.match(candidateFilter,
    new RegExp(`_os_sr_cand_ta_value eq null or os_sr_cand_ta/os_sr_taid eq ${guid("6")} and startswith\\(os_sr_cand_ta/os_sr_ta_nm`));
  const candidateSelect = new URLSearchParams(candidateResponse.query.slice(1)).get("$select");
  assert.equal(candidateSelect.includes("_ownerid_value"), false);
  assert.equal(candidateResponse.entities.some((row) =>
    row["_os_sr_cand_pos_value@OData.Community.Display.V1.FormattedValue"] === "Outside marker"), false);
  assert.match(candidateResponse.query, /%5B%5B%5DSYNTHETIC-E2E%5D/);
  for (const table of ["os_sr_pos", "os_sr_csrc", "os_sr_ta", "os_sr_loc"]) {
    const response = lastResponse(ui.server, table);
    assert.deepEqual(response.entities.map((row) => row[`${table}id`]), [guid("6")],
      `${table} query ${response.query}`);
    const filter = new URLSearchParams(response.query.slice(1)).get("$filter");
    const idAttribute = `${table}id`;
    const roomFilter = table === "os_sr_loc" ? " and os_sr_loc_rmeml ne null" : "";
    assert.equal(filter, `statecode eq 0${roomFilter} and ${idAttribute} eq ${guid("6")} and ` +
      `startswith(${referenceNames[table]},'[[]DEV]')`);
    assert.ok(response.entities.every((row) => row[`${table}id`] !== guid("9")));
  }
  const position = await ui.methods.getActiveReference("os_sr_pos", guid("6"));
  assert.equal(position.id, guid("6"));
  assert.equal(position.entitySetName, "os_sr_poses");
  assert.equal(await ui.methods.openCandidate(id), true);
  assert.equal(ui.server.requests.some((request) => request.operation === "retrieveRecord"), false);

  const direct = await ui.methods.retrieveCandidateRecord(id, "?$select=os_sr_candid,os_sr_cand_nm");
  assert.equal(direct.os_sr_candid, id);
  const readback = await ui.methods.resolveCreatedCandidate(
    fixture.correlation, fixture.candidate.os_sr_cand_nm, fixture.candidate.os_sr_cand_eml);
  assert.equal(readback.os_sr_candid, id);
  assert.deepEqual(lastResponse(ui.server, "os_sr_cand").entities.map((row) => row.os_sr_candid), [id]);

  const cases = [
    ...["os_sr_pos", "os_sr_csrc", "os_sr_ta", "os_sr_loc"].flatMap((table) => [
      { table, invoke: (methods) => methods.getLookupName(table, guid("9")) },
      ...[guid("7"), guid("8")].map((recordId) => ({
        table, active: true, recordId, invoke: (methods) => methods.getActiveReference(table, recordId)
      }))
    ]),
    ...[orgId, guid("3"), guid("4"), guid("5"), guid("e"), guid("f")].map((recordId) => ({
      table: "os_sr_cand", invoke: (methods) => methods.retrieveCandidateRecord(recordId, "?$select=os_sr_candid")
    }))
  ];
  for (const item of cases) {
    const isolated = await createConsoleWithDeferredCandidates({
      simulatedIsolation: true, fixtures: fixture.fixtures,
      serverOptions: { authorized: fixture.authorized }
    });
    const before = isolated.server.requests.length;
    await assert.rejects(() => item.invoke(isolated.methods));
    assert.equal(isolated.server.requests.length, before + 1);
    const response = lastResponse(isolated.server, item.table);
    assert.deepEqual(response.entities, []);
    assert.equal(isolated.methods.isCandidateCoreEnabled(), false);
    if (item.active) {
      const filter = new URLSearchParams(response.query.slice(1)).get("$filter");
      assert.equal(filter, `${item.table}id eq ${item.recordId} and statecode eq 0 and ` +
        `${item.table}id eq ${guid("6")} and ` +
        `startswith(${referenceNames[item.table]},'[[]DEV]')`);
    }
  }
  const detail = await createConsoleWithDeferredCandidates({
    simulatedIsolation: true, fixtures: fixture.fixtures,
    serverOptions: { authorized: fixture.authorized }
  });
  assert.equal(await detail.methods.openCandidate(guid("4")), false);
  assert.deepEqual(lastResponse(detail.server, "os_sr_cand").entities, []);
});

test("related lists and direct schedule reads apply the selected Candidate's server predicate", async () => {
  const fixture = scopedFixtures();
  const ui = await createConsoleWithDeferredCandidates({
    simulatedIsolation: true, fixtures: fixture.fixtures,
    serverOptions: { authorized: fixture.authorized }
  });
  await ui.methods.renderCallHistory(id);
  assert.deepEqual(lastResponse(ui.server, "os_sr_call").entities.map((row) => row.os_sr_callid), [guid("a")]);
  await ui.methods.renderCallHistory(orgId);
  assert.deepEqual(lastResponse(ui.server, "os_sr_call").entities, []);
  const callFilter = new URLSearchParams(lastResponse(ui.server, "os_sr_call").query.slice(1)).get("$filter");
  assert.match(callFilter, /startswith\(os_sr_call_cand\/os_sr_cand_nm,'\[\[\]SYNTHETIC-E2E\]'\)/);

  await ui.methods.renderStatusHistory(orgId);
  assert.deepEqual(lastResponse(ui.server, "os_sr_csh").entities, []);
  await ui.methods.renderSchedulingDetails(orgId);
  assert.deepEqual(lastResponse(ui.server, "os_sr_intv").entities, []);
  assert.equal((await ui.methods.findRound1Schedules(orgId)).length, 0);
  assert.deepEqual(lastResponse(ui.server, "os_sr_intv").entities, []);
  const good = await ui.methods.retrieveInterviewRecord(guid("a"), id,
    "?$select=os_sr_intvid,_os_sr_intv_cand_value,_os_sr_intv_ta_value,_os_sr_intv_loc_value",
    { ta: guid("6"), location: guid("6") });
  assert.equal(good.os_sr_intvid, guid("a"));
  const scheduleFilter = new URLSearchParams(lastResponse(ui.server, "os_sr_intv").query.slice(1)).get("$filter");
  assert.ok(scheduleFilter.includes(`_os_sr_intv_ta_value eq ${guid("6")}`));
  assert.ok(scheduleFilter.includes(`_os_sr_intv_loc_value eq ${guid("6")}`));
  fixture.fixtures.os_sr_intv[0]._os_sr_intv_ta_value = guid("9");
  await assert.rejects(() => ui.methods.retrieveInterviewRecord(guid("a"), id,
    "?$select=os_sr_intvid,_os_sr_intv_ta_value", { ta: guid("6"), location: guid("6") }));
  assert.deepEqual(lastResponse(ui.server, "os_sr_intv").entities, []);
  for (const [scheduleId, candidateId] of [[guid("b"), id], [guid("a"), orgId]]) {
    const isolated = await createConsoleWithDeferredCandidates({
      simulatedIsolation: true, fixtures: fixture.fixtures,
      serverOptions: { authorized: fixture.authorized }
    });
    const before = isolated.server.requests.length;
    await assert.rejects(() => isolated.methods.retrieveInterviewRecord(scheduleId, candidateId, "?$select=os_sr_intvid"));
    assert.equal(isolated.server.requests.length, before + 1);
    assert.deepEqual(lastResponse(isolated.server, "os_sr_intv").entities, []);
  }
});

test("regression: synthetic Candidate-list reads are scoped before retrieval and display", async () => {
  const fixture = scopedFixtures();
  fixture.fixtures.os_sr_cand = fixture.fixtures.os_sr_cand.map((row, index) => ({
    ...row, os_sr_cand_cnum: `SYNTHETIC-${index + 1}`
  }));
  const ui = await createConsole({
    simulatedIsolation: true,
    fixtures: fixture.fixtures,
    serverOptions: { authorized: fixture.authorized }
  });
  const request = ui.server.requests.find((item) =>
    item.table === "os_sr_cand" && item.transport === "fetch");
  assert.ok(request, "Synthetic initialization must issue its Candidate-list request.");
  const filter = new URLSearchParams(request.query.slice(1)).get("$filter");
  const response = lastResponse(ui.server, "os_sr_cand");
  assert.deepEqual({
    filter,
    retrievedOutOfScopeIds: response.entities
      .filter((row) => row.os_sr_candid !== id)
      .map((row) => row.os_sr_candid),
    displayedOutOfScopeNumbers: renderedCandidateNumbers(ui)
      .filter((number) => number !== "SYNTHETIC-1")
  }, {
    filter: expectedSyntheticCandidateFilter(),
    retrievedOutOfScopeIds: [],
    displayedOutOfScopeNumbers: []
  });
});

test("post-fix regression: Candidate list is scoped despite server-readable rows (baseline #6+#8 was unfiltered)", async () => {
  const fixture = scopedFixtures();
  const ui = await createConsole({
    simulatedIsolation: true,
    fixtures: fixture.fixtures,
    configuration: { approvedReferences: [guid("6")] },
    serverOptions: { authorized: fixture.authorized }
  });
  const candidates = lastResponse(ui.server, "os_sr_cand").entities;
  const candidateListRequest = ui.server.requests.find((request) =>
    request.table === "os_sr_cand" && request.transport === "fetch");
  assert.equal(new URLSearchParams(candidateListRequest.query.slice(1)).get("$filter"),
    expectedSyntheticCandidateFilter());
  for (const recordId of [guid("4"), guid("5"), guid("e"), guid("f")]) {
    assert.equal(fixture.authorized("os_sr_cand",
      fixture.fixtures.os_sr_cand.find((row) => row.os_sr_candid === recordId)), true,
    `Adversarial Candidate ${recordId} remains independently server-readable.`);
  }
  assert.deepEqual(candidates.map((row) => row.os_sr_candid), [id]);
  const markerOnlyReferences = await ui.server.api.retrieveMultipleRecords("os_sr_ta",
    `?$select=os_sr_taid,os_sr_ta_nm&$filter=${encodeURIComponent(
      "statecode eq 0 and startswith(os_sr_ta_nm,'[[]DEV]')")}`);
  assert.ok(markerOnlyReferences.entities.some((row) => row.os_sr_taid === guid("9")),
    "A browser-provided approved-reference list does not authorize or exclude server rows.");
  assert.equal(ui.methods.isCandidateCoreEnabled(), true);
  assert.deepEqual(renderedCandidateNumbers(ui), ["SYN-001"]);
  assert.doesNotMatch(ui.element("candidate-rows").textContent, /Outside marker|outside@example|Candidate One/);
});

test("OBSERVED DEFECT: a related lookup annotation may reach a fixture response before scoped readback fails", async () => {
  const fixture = scopedFixtures();
  const schedule = fixture.fixtures.os_sr_intv[0];
  schedule._os_sr_intv_ta_value = guid("9");
  schedule["_os_sr_intv_ta_value@OData.Community.Display.V1.FormattedValue"] = "[DEV] unapproved fixture";
  const ui = await createConsoleWithDeferredCandidates({
    simulatedIsolation: true,
    fixtures: fixture.fixtures,
    serverOptions: { authorized: fixture.authorized }
  });
  await assert.rejects(() => ui.methods.renderSchedulingDetails(id));
  const response = lastResponse(ui.server, "os_sr_intv");
  assert.equal(response.entities[0]["_os_sr_intv_ta_value@OData.Community.Display.V1.FormattedValue"],
    "[DEV] unapproved fixture");
  assert.doesNotMatch(ui.element("schedule-history-rows").textContent, /Unapproved fixture/);
  assert.equal(ui.methods.isCandidateCoreEnabled(), false);
});

test("filtered Candidate and reference failures never retry with a broader query", async () => {
  const candidateFilterMismatches = [];
  for (const status of [400, 429, "TIMEOUT"]) {
    for (const failingTable of ["os_sr_ta", "os_sr_cand"]) {
      const fixture = scopedFixtures();
      const ui = await createConsoleWithDeferredCandidates({
        simulatedIsolation: true, fixtures: fixture.fixtures,
        serverOptions: {
          authorized: fixture.authorized,
          fail: (table, _query, operation) => table === failingTable &&
            (failingTable === "os_sr_cand" ? operation === "fetch" :
              operation === "retrieveMultipleRecords")
            ? Object.assign(new Error("SYNTHETIC_FAILURE"), { status }) : null
        }
      });
      const attempts = ui.server.requests.filter((request) =>
        request.table === failingTable);
      assert.equal(attempts.length, 1);
      const filter = new URLSearchParams(attempts[0].query.slice(1)).get("$filter");
      if (failingTable === "os_sr_cand") {
        if (filter !== expectedSyntheticCandidateFilter()) {
          candidateFilterMismatches.push({ status, phase: "initial", filter });
        }
      }
      else assert.match(filter, /startswith\(/);
      assert.doesNotMatch(ui.element("notice").textContent, /SYNTHETIC_FAILURE/);
      assert.equal(ui.methods.isCandidateCoreEnabled(), false);
      assert.equal(ui.element("create-button").disabled, true);
      assert.equal(ui.element("refresh-button").disabled, true);
      if (failingTable === "os_sr_ta") {
        await assert.rejects(() => ui.methods.getLookupName("os_sr_ta", guid("6")));
      } else {
        await assert.rejects(() => ui.methods.retrieveCandidateRecord(id, "?$select=os_sr_candid"));
      }
      const afterDirect = ui.server.requests.filter((request) =>
        request.table === failingTable);
      assert.equal(afterDirect.length, 1);
      const directFilters = afterDirect.map((request) =>
        new URLSearchParams(request.query.slice(1)).get("$filter"));
      if (failingTable === "os_sr_cand") {
        directFilters.forEach((directFilter, index) => {
          if (directFilter !== expectedSyntheticCandidateFilter()) {
            candidateFilterMismatches.push({ status, phase: "after-direct", index, filter: directFilter });
          }
        });
      } else {
        assert.ok(directFilters.every((directFilter) => directFilter.includes("startswith(")));
      }
      await assert.rejects(() => ui.methods.invokeCandidateCore("RecordCall", { CandidateId: id }, id));
      assert.deepEqual(ui.fetchCalls, []);
    }
  }
  assert.deepEqual(candidateFilterMismatches, []);
});

test("related-read failures do not fall back to an unscoped list or direct schedule read", async () => {
  for (const [table, invoke] of [
    ["os_sr_call", (methods) => methods.renderCallHistory(id)],
    ["os_sr_csh", (methods) => methods.renderStatusHistory(id)],
    ["os_sr_intv", (methods) => methods.renderSchedulingDetails(id)]
  ]) {
    const fixture = scopedFixtures();
    const ui = await createConsoleWithDeferredCandidates({
      simulatedIsolation: true, fixtures: fixture.fixtures,
      serverOptions: {
        authorized: fixture.authorized,
        fail: (requested, _query, operation) => requested === table && operation === "retrieveMultipleRecords"
          ? new Error("SYNTHETIC_RELATED_FAILURE") : null
      }
    });
    await assert.rejects(() => invoke(ui.methods));
    if (table === "os_sr_intv") {
      await assert.rejects(() => ui.methods.retrieveInterviewRecord(guid("a"), id, "?$select=os_sr_intvid"));
    }
    const attempts = ui.server.requests.filter((request) => request.table === table);
    assert.equal(attempts.length, 1);
    assert.equal(ui.methods.isCandidateCoreEnabled(), false);
    assert.ok(attempts.every((request) => request.operation === "retrieveMultipleRecords" &&
      new URLSearchParams(request.query.slice(1)).get("$filter").includes("startswith(")));
  }
});

test("synthetic Candidate filters retain rows with optional reference lookups unset", async () => {
  const fixture = scopedFixtures();
  const withoutReferences = fixture.candidate;
  for (const field of ["_os_sr_cand_pos_value", "_os_sr_cand_csrc_value", "_os_sr_cand_ta_value",
    "os_sr_cand_pos", "os_sr_cand_csrc", "os_sr_cand_ta"]) delete withoutReferences[field];
  delete withoutReferences["_os_sr_cand_pos_value@OData.Community.Display.V1.FormattedValue"];
  const ui = await createConsoleWithDeferredCandidates({
    simulatedIsolation: true, fixtures: fixture.fixtures,
    serverOptions: {
      authorized: (table, row) => fixture.authorized(table, row) ||
        (table === "os_sr_cand" && row.os_sr_candid === guid("d"))
    }
  });
  const candidate = await ui.methods.retrieveCandidateRecord(id, "?$select=os_sr_candid");
  assert.equal(candidate.os_sr_candid, id);
  assert.deepEqual(lastResponse(ui.server, "os_sr_cand").entities.map((row) => row.os_sr_candid), [id]);
});

test("synthetic paging reuses the server continuation link without broadening the original scope", async () => {
  const fixture = scopedFixtures();
  fixture.fixtures.os_sr_cand = [
    { ...fixture.candidate, os_sr_cand_cnum: "SYNTHETIC-PAGE-1" },
    { ...fixture.candidate, os_sr_cand_cnum: "SYNTHETIC-PAGE-2" }
  ];
  const ui = await createConsole({
    simulatedIsolation: true,
    fixtures: fixture.fixtures,
    serverOptions: { candidateListPageSize: 1, authorized: fixture.authorized }
  });
  await ui.element("candidate-next-page").listeners.click();
  const firstPage = ui.server.responses.find((response) => response.table === "os_sr_cand");
  const candidateIds = ui.server.responses.filter((response) => response.table === "os_sr_cand")
    .flatMap((response) => response.entities.map((row) => row.os_sr_candid));
  const continuationFilter = firstPage.nextLink
    ? new URL(firstPage.nextLink).searchParams.get("$filter")
    : null;
  assert.deepEqual({
    firstPageFilter: new URLSearchParams(firstPage.query.slice(1)).get("$filter"),
    continuationFilter,
    followedContinuation: ui.server.requests.some((request) =>
      request.table === "os_sr_cand" && request.query === firstPage.nextLink),
    candidateIds
  }, {
    firstPageFilter: expectedSyntheticCandidateFilter(),
    continuationFilter: expectedSyntheticCandidateFilter(),
    followedContinuation: true,
    candidateIds: [id, id]
  });
});

test("a failed synthetic Candidate continuation closes the Console without replaying a broader query", async () => {
  const fixture = scopedFixtures();
  fixture.fixtures.os_sr_cand = [
    { ...fixture.candidate, os_sr_cand_cnum: "SYNTHETIC-PAGE-1" },
    { ...fixture.candidate, os_sr_cand_cnum: "SYNTHETIC-PAGE-2" }
  ];
  const ui = await createConsole({
    simulatedIsolation: true,
    fixtures: fixture.fixtures,
    serverOptions: {
      candidateListPageSize: 1,
      authorized: fixture.authorized,
      fail: (table, query, operation) => table === "os_sr_cand" && operation === "fetch" &&
        new URL(query, orgUrl).searchParams.has("$fixturePage")
        ? Object.assign(new Error("SYNTHETIC_CONTINUATION_FAILURE"), { status: 429 }) : null
    }
  });
  const first = ui.server.responses.find((response) => response.table === "os_sr_cand");
  await ui.element("candidate-next-page").listeners.click();
  const attempts = ui.server.requests.filter((request) =>
    request.table === "os_sr_cand" && request.transport === "fetch");
  assert.equal(attempts.length, 2);
  assert.equal(attempts[1].query, first.nextLink);
  assert.equal(ui.methods.isCandidateCoreEnabled(), false);
  assert.equal(ui.element("create-button").disabled, true);
  assert.deepEqual(attempts.map((request) => request.query), [first.query, first.nextLink]);
  assert.doesNotMatch(ui.element("notice").textContent, /SYNTHETIC_CONTINUATION_FAILURE/);
});

test("NORMAL reference continuation failures do not replay a broader query", async () => {
  const fixture = scopedFixtures();
  const ui = await createConsole({
    mode: "PROD", syntheticDataOnly: false, testReferenceMode: "NORMAL", fixtures: fixture.fixtures,
    serverOptions: {
      pageSize: 1,
      authorized: fixture.authorized,
      fail: (table, query) => table === "os_sr_ta" && query.startsWith("?__fixtureContinuation=")
        ? Object.assign(new Error("SYNTHETIC_CONTINUATION_FAILURE"), { status: 429 }) : null
    }
  });
  const first = ui.server.responses.find((response) => response.table === "os_sr_ta");
  const attempts = ui.server.requests.filter((request) => request.table === "os_sr_ta");
  assert.equal(attempts.length, 2, JSON.stringify({
    state: ui.methods.getTestState(), requests: ui.server.requests,
    responses: ui.server.responses
  }));
  assert.equal(attempts[1].query, first.nextLink);
  assert.equal(ui.methods.isCandidateCoreEnabled(), true);
  assert.equal(ui.element("create-button").disabled, true);
  assert.doesNotMatch(ui.element("notice").textContent, /SYNTHETIC_CONTINUATION_FAILURE/);
});

for (const mode of ["DEV", "TEST"]) {
  test(`${mode} synthetic Candidate and reference paths fail before emitting any row query`, async () => {
    const ui = await createConsole({
      mode,
      configuration: { syntheticIsolationVerified: true, approvedReferences: [id] },
      fixtures: {
        os_sr_cand: [
          { os_sr_candid: id, os_sr_cand_nm: "[SYNTHETIC-E2E] sample", os_sr_cand_eml: "sample@example.invalid" },
          { os_sr_candid: orgId, os_sr_cand_nm: "Outside sample", os_sr_cand_eml: "other@example.invalid" }
        ],
        os_sr_ta: [
          { os_sr_taid: id, os_sr_ta_nm: "[DEV] approved test", statecode: 0 },
          { os_sr_taid: orgId, os_sr_ta_nm: "[DEV] unapproved test", statecode: 0 }
        ]
      }
    });
    assert.equal(ui.methods.isCandidateCoreEnabled(), false);
    assert.equal(ui.element("create-button").disabled, true);
    assert.equal(ui.element("refresh-button").disabled, true);
    assert.equal(ui.hasElement("dev-fallback-control"), false);
    assert.equal(ui.hasElement("dev-fallback-toggle"), false);
    assert.equal(ui.methods.isDevFallbackEnabled(), false);
    assert.equal(ui.actionButton.disabled, true);
    assert.match(ui.element("notice").textContent, /server-side synthetic data isolation/);

    await ui.element("refresh-button").listeners.click();
    assert.equal(await ui.methods.openCandidate(id), false);
    for (const invoke of [
      () => ui.methods.refreshCandidates(),
      () => ui.methods.getLookupName("os_sr_ta", id),
      () => ui.methods.loadLookupOptions("os_sr_ta", "candidate-assigned-ta", "Select"),
      () => ui.methods.getActiveReference("os_sr_ta", id),
      () => ui.methods.resolveCreatedCandidate(id, "[SYNTHETIC-E2E] sample", "sample@example.invalid"),
      () => ui.methods.renderCallHistory(id),
      () => ui.methods.renderStatusHistory(id),
      () => ui.methods.renderSchedulingDetails(id),
      () => ui.methods.invokeCandidateCore("CreateCandidate", {}, id)
    ]) await assert.rejects(invoke);
    assert.deepEqual(ui.server.requests, []);
    assert.deepEqual(ui.server.responses, []);
    assert.deepEqual(ui.fetchCalls, []);
  });
}

test("explicit NORMAL mode loads non-synthetic Candidate Core and excludes inactive references", async () => {
  const active = { os_sr_posid: id, os_sr_pos_ttl: "Synthetic position A", statecode: 0 };
  const inactive = { os_sr_posid: orgId, os_sr_pos_ttl: "Synthetic position B", statecode: 1 };
  const candidate = {
    os_sr_candid: id, os_sr_cand_cnum: "SYN-001", os_sr_cand_nm: "Synthetic candidate",
    os_sr_cand_eml: "sample@example.invalid", os_sr_cand_stat: 100010000
  };
  const ui = await createConsole({
    mode: "DEV",
    syntheticDataOnly: true,
    configuration: {
      candidateOperationMode: "SingleUserDev",
      normalModeEnabled: true,
      devDirectWriteFallbackEnabled: false
    },
    testReferenceMode: "NORMAL",
    fixtures: { os_sr_pos: [active, inactive], os_sr_cand: [candidate] }
  });

  assert.equal(ui.methods.isCandidateCoreEnabled(), true);
  assert.deepEqual(ui.fetchCalls, []);
  assert.equal(ui.element("workflow-path-badge").textContent, "CANDIDATE CORE PATH");
  const response = ui.server.responses.find((entry) => entry.table === "os_sr_pos");
  assert.ok(response);
  assert.equal(new URLSearchParams(response.query.slice(1)).get("$filter"), "statecode eq 0");
  assert.deepEqual(response.entities, [active]);
  assert.equal(ui.server.requests.filter((request) => request.operation === "retrieveMultipleRecords").length, 5);
  assert.equal(await ui.methods.openCandidate(id), true);
  assert.equal(ui.element("detail-heading").textContent, "Synthetic candidate");
  const result = await ui.methods.invokeCandidateCore("RecordCall", { CandidateId: id }, id);
  assert.equal(result.result.ResultCode, "Applied");
  assert.equal(ui.fetchCalls.length, 1);
  assert.equal(ui.fetchCalls[0][0], "/api/data/v9.2/os_sr_cact");
  assert.equal(JSON.parse(ui.fetchCalls[0][1].body).ActionType, "RecordCall");
});

test("NORMAL Create Candidate sends selected references once and reports the server-generated number", async () => {
  const positionId = guid("5");
  const sourceId = guid("6");
  const taId = guid("7");
  const candidateId = guid("8");
  const fixtures = {
    os_sr_cand: [],
    os_sr_pos: [{ os_sr_posid: positionId, os_sr_pos_ttl: "Senior Engineer", statecode: 0 }],
    os_sr_csrc: [{ os_sr_csrcid: sourceId, os_sr_csrc_nm: "Referral", statecode: 0 }],
    os_sr_ta: [{ os_sr_taid: taId, os_sr_ta_nm: "Recruiter One", statecode: 0 }],
    os_sr_loc: []
  };
  let requestBody;
  let finishRequest;
  let coreCalls = 0;
  const pendingResponse = new Promise((resolve) => { finishRequest = resolve; });
  const ui = await createConsole({
    mode: "DEV",
    syntheticDataOnly: true,
    configuration: {
      candidateOperationMode: "SingleUserDev",
      normalModeEnabled: true,
      devDirectWriteFallbackEnabled: false
    },
    fixtures,
    testReferenceMode: "NORMAL",
    coreFetch: async (_url, request) => {
      coreCalls += 1;
      requestBody = JSON.parse(request.body);
      return pendingResponse;
    }
  });
  ui.element("candidate-name").value = "Normal Candidate";
  ui.element("candidate-email").value = "candidate@example.invalid";
  ui.element("candidate-phone").value = "+15550101001";
  ui.element("candidate-cv-url").value = "https://careers.example.invalid/candidate";
  ui.element("candidate-position").value = positionId;
  ui.element("candidate-source").value = sourceId;
  ui.element("candidate-assigned-ta").value = taId;
  const state = ui.methods.getTestState();
  assert.equal(state.referenceMode, "NORMAL");
  assert.equal(state.workspaceReady, true,
    `${ui.element("notice").textContent}; ${JSON.stringify(ui.server.requests)}`);
  assert.equal(state.referencesReady, true);
  assert.equal(state.environmentPolicy.mode, "PROD");
  assert.equal(state.environmentPolicy.syntheticDataOnly, false);
  assert.equal(ui.methods.isCandidateCoreEnabled(), true);

  const submit = ui.element("candidate-form").listeners.submit;
  const firstSubmission = submit({ preventDefault() {} });
  for (let attempt = 0; attempt < 100 && coreCalls === 0; attempt++) {
    await new Promise((resolve) => setImmediate(resolve));
  }
  assert.equal(coreCalls, 1, ui.element("notice").textContent);
  await submit({ preventDefault() {} });
  assert.equal(coreCalls, 1, "The busy guard prevents a second in-flight API submission.");
  assert.equal(requestBody.PositionId, positionId);
  assert.equal(requestBody.CandidateSourceId, sourceId);
  assert.equal(requestBody.AssignedTaId, taId);
  assert.equal(requestBody.CandidatePhone, "+15550101001");
  assert.equal(requestBody.CandidateCvUrl, "https://careers.example.invalid/candidate");
  assert.equal(Object.hasOwn(requestBody, "SyntheticScopeId"), false);
  assert.equal(Object.hasOwn(requestBody, "CandidateNumber"), false);
  assert.equal(ui.fetchCalls.length, 1, "NORMAL mode does not request synthetic isolation proof.");

  fixtures.os_sr_cand.push({
    os_sr_candid: candidateId,
    os_sr_cand_corid: requestBody.CorrelationId,
    os_sr_cand_cnum: "CAND-NORMAL-0001",
    os_sr_cand_nm: "Normal Candidate",
    os_sr_cand_eml: "candidate@example.invalid",
    os_sr_cand_phn: "+15550101001",
    os_sr_cand_cvurl: "https://careers.example.invalid/candidate",
    os_sr_cand_stat: 100010000,
    _os_sr_cand_pos_value: positionId,
    _os_sr_cand_csrc_value: sourceId,
    _os_sr_cand_ta_value: taId,
    createdon: "2026-11-12T00:00:00Z"
  });
  finishRequest({
    ok: true,
    text: async () => JSON.stringify({
      ResultCode: "Applied",
      CreatedCandidateId: candidateId,
      CandidateNumber: "CAND-NORMAL-0001",
      CurrentStatus: 100010000
    })
  });
  await firstSubmission;

  assert.equal(ui.element("notice").textContent,
    "Candidate CAND-NORMAL-0001 created successfully through Candidate Core.");
  assert.equal(ui.element("detail-panel").hidden, true);
  assert.equal(lastResponse(ui.server, "os_sr_cand").entities[0].os_sr_candid, candidateId);
});

test("NORMAL Create Candidate explains server authorization rejection without claiming uncertainty", async () => {
  const fixtures = {
    os_sr_cand: [],
    os_sr_pos: [],
    os_sr_csrc: [],
    os_sr_ta: [],
    os_sr_loc: []
  };
  const ui = await createConsole({
    mode: "DEV",
    syntheticDataOnly: true,
    configuration: {
      candidateOperationMode: "SingleUserDev",
      normalModeEnabled: true,
      devDirectWriteFallbackEnabled: false
    },
    fixtures,
    testReferenceMode: "NORMAL",
    coreFetch: async () => ({
      ok: false,
      text: async () => JSON.stringify({
        error: {
          message: "CANDIDATE_CORE_OPERATION_REJECTED:CREATE_CANDIDATE:AUTHORIZATION:NORMAL_CREATE_PRIVILEGE_REQUIRED"
        }
      })
    })
  });
  ui.element("candidate-name").value = "Normal Candidate";
  ui.element("candidate-email").value = "candidate@example.invalid";
  await ui.element("candidate-form").listeners.submit({ preventDefault() {} });

  assert.match(ui.element("notice").textContent,
    /rejected by server authorization\. Contact an administrator; no Candidate was created/);
  assert.doesNotMatch(ui.element("notice").textContent, /outcome is uncertain/);
});

test("NORMAL reference selectors match all Active records without name-prefix exclusions", async () => {
  const lower = { os_sr_taid: id, os_sr_ta_nm: "[dev] synthetic reference", statecode: 0 };
  const upper = { os_sr_taid: orgId, os_sr_ta_nm: "[DEV] synthetic reference", statecode: 0 };
  const ui = await createConsole({
    mode: "DEV",
    syntheticDataOnly: true,
    configuration: {
      candidateOperationMode: "SingleUserDev",
      normalModeEnabled: true,
      devDirectWriteFallbackEnabled: false
    },
    testReferenceMode: "NORMAL",
    fixtures: { os_sr_ta: [lower, upper] }
  });
  const labels = ui.element("candidate-assigned-ta").children.map((option) => option.textContent);
  assert.ok(labels.includes(lower.os_sr_ta_nm));
  assert.equal(labels.includes(upper.os_sr_ta_nm), true);
  assert.ok(lastResponse(ui.server, "os_sr_ta").entities.some((row) => row.os_sr_taid === id));
});

test("a disabled NORMAL mode keeps reference browsing but blocks Candidate access and writes", async () => {
  const candidate = {
    os_sr_candid: id, os_sr_cand_cnum: "CAND-001", os_sr_cand_nm: "Real candidate",
    os_sr_cand_eml: "candidate@example.invalid", os_sr_cand_stat: 100010000
  };
  const ui = await createConsole({
    mode: "DEV",
    syntheticDataOnly: true,
    configuration: {
      candidateOperationMode: "SingleUserDev",
      normalModeEnabled: false,
      devDirectWriteFallbackEnabled: false
    },
    testReferenceMode: "NORMAL",
    fixtures: {
      os_sr_cand: [candidate],
      os_sr_pos: [{ os_sr_posid: id, os_sr_pos_ttl: "Active position", statecode: 0 }],
      os_sr_csrc: [{ os_sr_csrcid: orgId, os_sr_csrc_nm: "Active source", statecode: 0 }],
      os_sr_ta: [{ os_sr_taid: guid("3"), os_sr_ta_nm: "Active TA", statecode: 0 }]
    }
  });

  assert.equal(ui.methods.isCandidateCoreEnabled(), false);
  assert.equal(ui.element("create-button").disabled, true);
  assert.equal(ui.server.requests.some((request) =>
    request.table === "os_sr_cand" && request.operation === "retrieveMultipleRecords"), false);
  assert.deepEqual(ui.fetchCalls, []);
  assert.match(ui.element("notice").textContent, /Candidate reads and writes remain blocked/);
});

test("owner-facing Console defaults to NORMAL, hides data-mode controls and loads Active references", async () => {
  const activePosition = { os_sr_posid: id, os_sr_pos_ttl: "Synthetic position A", statecode: 0 };
  const inactivePosition = { os_sr_posid: orgId, os_sr_pos_ttl: "Inactive position", statecode: 1 };
  const activeSource = { os_sr_csrcid: guid("5"), os_sr_csrc_nm: "Synthetic source", statecode: 0 };
  const activeTa = { os_sr_taid: guid("6"), os_sr_ta_nm: "Synthetic TA", statecode: 0 };
  const activeRoom = {
    os_sr_locid: guid("7"), os_sr_loc_nm: "Synthetic room", os_sr_loc_rmeml: "room@example.invalid", statecode: 0
  };
  const ui = await createConsole({
    mode: "DEV",
    syntheticDataOnly: true,
    configuration: {
      candidateOperationMode: "SingleUserDev",
      normalModeEnabled: true,
      devDirectWriteFallbackEnabled: false
    },
    testReferenceMode: null,
    fixtures: {
      os_sr_pos: [activePosition, inactivePosition],
      os_sr_csrc: [activeSource],
      os_sr_ta: [activeTa],
      os_sr_loc: [activeRoom]
    }
  });
  assert.equal(ui.methods.getTestState().referenceMode, "NORMAL");
  assert.equal(ui.methods.isCandidateCoreEnabled(), true);
  assert.equal(ui.methods.isDevFallbackEnabled(), false);
  assert.equal(ui.hasElement("candidate-data-mode"), false);
  assert.equal(ui.hasElement("reference-mode-status"), false);
  assert.equal(ui.hasElement("dev-fallback-control"), false);
  assert.equal(ui.hasElement("dev-fallback-toggle"), false);
  assert.equal(ui.element("candidate-position").children.some((option) =>
    option.textContent === activePosition.os_sr_pos_ttl), true);
  assert.equal(ui.element("candidate-position").children.some((option) =>
    option.textContent === inactivePosition.os_sr_pos_ttl), false);
  assert.equal(ui.element("candidate-source").children.some((option) =>
    option.textContent === activeSource.os_sr_csrc_nm), true);
  assert.equal(ui.element("candidate-assigned-ta").children.some((option) =>
    option.textContent === activeTa.os_sr_ta_nm), true);
  for (const table of ["os_sr_pos", "os_sr_csrc", "os_sr_ta", "os_sr_loc"]) {
    const request = ui.server.requests.find((item) =>
      item.table === table && item.operation === "retrieveMultipleRecords");
    assert.ok(request, `Expected NORMAL reference read for ${table}`);
    assert.match(new URLSearchParams(request.query.slice(1)).get("$filter"), /statecode eq 0/);
  }
});
