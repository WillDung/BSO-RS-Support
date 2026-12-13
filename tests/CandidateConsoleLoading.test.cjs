"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const test = require("node:test");

const resourceDirectory = path.join(__dirname, "..", "solutions", "CandidateConsole", "WebResources", "os_", "bso");
const script = fs.readFileSync(path.join(resourceDirectory, "candidate-console.js"), "utf8");
const html = fs.readFileSync(path.join(resourceDirectory, "candidate-console.html"), "utf8");
const css = fs.readFileSync(path.join(resourceDirectory, "candidate-console.css"), "utf8");

function extractFunction(name) {
  const start = script.search(new RegExp(`  (?:async )?function ${name}\\(`));
  assert.notEqual(start, -1, `${name} is present`);
  const end = script.indexOf("\n  }", start);
  assert.notEqual(end, -1, `${name} has a function boundary`);
  return script.slice(start, end + 4);
}

class TestElement {
  constructor(tagName) {
    this.tagName = tagName;
    this.attributes = new Map();
    this.children = [];
    this.dataset = {};
    this.hidden = false;
    this.value = "";
    this._textContent = "";
  }

  appendChild(child) {
    this.children.push(child);
    return child;
  }

  append(...children) {
    children.forEach((child) => this.appendChild(child));
  }

  replaceChildren(...children) {
    this.children = [];
    this._textContent = "";
    children.forEach((child) => this.appendChild(child));
  }

  addEventListener() {}

  setAttribute(name, value) {
    this.attributes.set(name, String(value));
  }

  getAttribute(name) {
    return this.attributes.get(name) ?? null;
  }

  removeAttribute(name) {
    this.attributes.delete(name);
  }

  set textContent(value) {
    this._textContent = String(value);
    this.children = [];
  }

  get textContent() {
    return this._textContent + this.children.map((child) => child.textContent).join("");
  }

  get lastElementChild() {
    return this.children.at(-1) || null;
  }
}

function makeHarness() {
  const ids = [
    "candidate-list-panel", "candidate-list-loading", "candidate-list-status", "candidate-rows",
    "candidate-search", "candidate-status-filter", "call-history-rows", "status-history-rows",
    "schedule-history-rows", "detail-panel", "detail-loading-status", "candidate-details", "activity-mount"
  ];
  const elements = new Map(ids.map((id) => [id, new TestElement(id)]));
  const context = {
    document: { createElement: (tagName) => new TestElement(tagName) },
    $: (id) => {
      const element = elements.get(id);
      assert.ok(element, `element ${id} exists`);
      return element;
    },
    candidateListInitialized: false,
    currentRows: [],
    candidatePageRequests: [null],
    candidatePageNumber: 1,
    candidateTotalCount: null,
    candidateHasNextPage: false,
    candidateListRequestId: 0,
    selectedCandidate: null,
    busy: false,
    activitySection: null,
    environmentPolicy: { candidateOperationMode: "Normal", allowed: false, syntheticDataOnly: false },
    TABLES: {
      candidate: {
        id: "candidateId", number: "candidateNumber", name: "candidateName", email: "email",
        phone: "phone", position: "position", source: "source", assignedTa: "assignedTa", status: "status"
      }
    },
    STATUS: { needCall: 1 },
    STATUS_LABELS: { 1: "Need Call" },
    choiceLabel: (record, attribute) => record[attribute] === 1 ? "Need Call" : "",
    formatted: () => "",
    formatDate: () => "",
    canRecordCall: () => true,
    isCandidateCoreEnabled: () => true,
    isCandidateAllowedByDataMode: () => true,
    requireSyntheticCandidates() {},
    updateCandidatePagination() {},
    readNormalCandidatePage: async () => ({ rows: [], hasNextPage: false, totalCount: 0, nextRequest: null }),
    readSingleUserDevCandidatePage: async () => ({ rows: [], hasNextPage: false, totalCount: 0, nextRequest: null }),
    candidateStatusBadge: () => new TestElement("span"),
    openCandidate() {},
    showCallPanel() {}
  };
  const functions = [
    "appendCell", "createLoadingSkeleton", "finishCandidateListLoading",
    "setCandidateListLoading", "setCandidateListMessage", "setHistoryMessage",
    "setDetailLoading", "finishDetailLoading", "renderCandidateRows", "refreshCandidates",
    "activityContainer", "setActivityMessage"
  ].map(extractFunction).join("\n");
  vm.runInNewContext(functions, context);
  return { context, elements };
}

test("candidate-list skeleton is announced and replaces only the initial placeholder", () => {
  const { context, elements } = makeHarness();
  const body = elements.get("candidate-rows");
  const initialRow = new TestElement("tr");
  body.appendChild(initialRow);

  context.setCandidateListLoading();

  assert.equal(elements.get("candidate-list-panel").getAttribute("aria-busy"), "true");
  assert.equal(elements.get("candidate-list-status").textContent, "Loading candidates.");
  assert.equal(elements.get("candidate-list-loading").hidden, false);
  assert.equal(body.children.length, 4);
  for (const row of body.children) {
    assert.equal(row.getAttribute("aria-hidden"), "true");
    assert.equal(row.children.length, 11);
  }

  context.candidateListInitialized = true;
  const lastLoadedRow = new TestElement("tr");
  body.replaceChildren(lastLoadedRow);
  context.setCandidateListLoading();
  assert.equal(body.children[0], lastLoadedRow);

  context.finishCandidateListLoading("Candidate list could not be refreshed.");
  assert.equal(elements.get("candidate-list-panel").getAttribute("aria-busy"), null);
  assert.equal(elements.get("candidate-list-loading").hidden, true);
  assert.equal(elements.get("candidate-list-status").textContent, "Candidate list could not be refreshed.");
  assert.equal(body.children[0], lastLoadedRow);
});

test("refresh preserves the last loaded rows while pending and announces a failed refresh", async () => {
  const { context, elements } = makeHarness();
  const body = elements.get("candidate-rows");
  const previousRow = new TestElement("tr");
  body.appendChild(previousRow);
  context.candidateListInitialized = true;

  let resolvePage;
  context.readNormalCandidatePage = () => new Promise((resolve) => { resolvePage = resolve; });
  const pending = context.refreshCandidates();
  assert.equal(elements.get("candidate-list-panel").getAttribute("aria-busy"), "true");
  assert.equal(body.children[0], previousRow);

  resolvePage({
    rows: [{
      candidateId: "synthetic-id",
      candidateNumber: "CAND-SYN-001",
      candidateName: "Synthetic Candidate",
      status: 1
    }],
    hasNextPage: false,
    totalCount: 1,
    nextRequest: null
  });
  assert.equal(await pending, true);
  assert.equal(elements.get("candidate-list-panel").getAttribute("aria-busy"), null);
  assert.equal(elements.get("candidate-list-status").textContent, "Candidate list updated.");
  assert.match(body.textContent, /Synthetic Candidate/);

  const lastLoadedRow = body.children[0];
  context.readNormalCandidatePage = async () => {
    throw new Error("synthetic read failed");
  };
  const failedRefresh = context.refreshCandidates();
  assert.equal(elements.get("candidate-list-panel").getAttribute("aria-busy"), "true");
  assert.equal(body.children[0], lastLoadedRow);
  await assert.rejects(failedRefresh, /synthetic read failed/);
  assert.equal(elements.get("candidate-list-panel").getAttribute("aria-busy"), null);
  assert.equal(elements.get("candidate-list-status").textContent, "Candidate list could not be refreshed.");
  assert.equal(body.children[0], lastLoadedRow);
});

test("detail and history loading states clear busy semantics after completion or failure", () => {
  const { context, elements } = makeHarness();
  context.setHistoryMessage("Loading history…");
  for (const id of ["call-history-rows", "status-history-rows", "schedule-history-rows"]) {
    const body = elements.get(id);
    assert.equal(body.getAttribute("aria-busy"), "true");
    assert.match(body.textContent, /Loading history…/);
    assert.equal(body.children[0].children[0].children.length, 1);
  }

  context.setHistoryMessage("History could not be loaded.");
  assert.equal(elements.get("call-history-rows").getAttribute("aria-busy"), null);

  context.setDetailLoading();
  assert.equal(elements.get("detail-panel").getAttribute("aria-busy"), "true");
  assert.equal(elements.get("candidate-details").children.length, 8);
  assert.equal(elements.get("detail-loading-status").textContent, "Loading candidate details and activity.");
  context.finishDetailLoading("Candidate details loaded.");
  assert.equal(elements.get("detail-panel").getAttribute("aria-busy"), null);
  assert.equal(elements.get("detail-loading-status").textContent, "Candidate details loaded.");

  context.setActivityMessage("Loading activity…", true);
  const activity = context.activityContainer();
  assert.equal(activity.getAttribute("role"), "status");
  assert.equal(activity.getAttribute("aria-busy"), "true");
  assert.match(activity.textContent, /Loading activity…/);
  context.setActivityMessage("Activity could not be loaded.");
  assert.equal(activity.getAttribute("aria-busy"), null);
  assert.equal(activity.textContent, "Activity could not be loaded.");
});

test("candidate row actions have candidate-specific accessible names", () => {
  const { context, elements } = makeHarness();
  context.renderCandidateRows([{
    candidateId: "synthetic-id",
    candidateNumber: "CAND-SYN-001",
    candidateName: "Synthetic Candidate",
    status: 1
  }]);

  const actions = elements.get("candidate-rows").children[0].children.at(-1).children;
  assert.equal(actions[0].getAttribute("aria-label"), "Open candidate CAND-SYN-001 Synthetic Candidate");
  assert.equal(actions[1].getAttribute("aria-label"), "Record call for candidate CAND-SYN-001 Synthetic Candidate");
});

function relativeLuminance(hex) {
  const channels = hex.match(/[0-9a-f]{2}/gi).map((channel) => parseInt(channel, 16) / 255)
    .map((channel) => channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4);
  return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2];
}

test("status badges retain text contrast and loading motion respects user preference", () => {
  const statusNames = ["need-call", "answered", "waiting", "scheduled", "offer", "failed", "unknown"];
  const rules = [...css.matchAll(/([^{}]+)\{([^{}]*)\}/g)];
  for (const name of statusNames) {
    const rule = rules.find(([, selectors]) =>
      selectors.split(",").some((selector) => selector.trim() === `.status-badge--${name}`));
    assert.ok(rule, `${name} status styling exists`);
    const foreground = rule[2].match(/color:\s*(#[0-9a-f]{6})/i)?.[1];
    const background = rule[2].match(/background:\s*(#[0-9a-f]{6})/i)?.[1];
    assert.ok(foreground && background, `${name} status uses explicit text and background colors`);
    const values = [relativeLuminance(foreground), relativeLuminance(background)].sort((a, b) => b - a);
    assert.ok((values[0] + 0.05) / (values[1] + 0.05) >= 4.5, `${name} status contrast is at least 4.5:1`);
  }
  assert.match(css, /@media\s*\(prefers-reduced-motion:\s*reduce\)[\s\S]*?\.loading-skeleton\s*\{[^}]*animation:\s*none/);
  assert.match(html, /id="candidate-list-status"[^>]*role="status"/);
  assert.match(html, /id="detail-loading-status"[^>]*role="status"/);
  assert.match(html, /id="detail-heading" tabindex="-1"/);
});
