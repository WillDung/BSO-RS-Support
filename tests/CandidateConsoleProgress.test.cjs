"use strict";
const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const source = fs.readFileSync(path.join(__dirname, "../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js"), "utf8");
const start = source.indexOf("  function renderRecruitmentProgress(status)");
const end = source.indexOf("  async function openCandidate(candidateId)", start);
assert.ok(start !== -1 && end > start);
const render = source.slice(start, end);

test("recruitment progress maps confirmed statuses without assuming unknown stages", () => {
  const progress = { children: [], replaceChildren() { this.children = []; },
    appendChild(child) { this.children.push(child); } };
  const document = { createElement: () => ({ setAttribute(name, value) { this[name] = value; } }) };
  const STATUS = { needCall: 100010000, answered: 100010001, waitingManualScheduling: 100010002,
    round1Scheduled: 100010003, offerExtended: 100010004, candidateFailed: 100010005 };
  const STATUS_LABELS = { 100010000: "Need Call Candidate", 100010001: "Candidate Answered",
    100010002: "Waiting Manual Scheduling", 100010003: "Round 1 Scheduled",
    100010004: "Offer Extended", 100010005: "Candidate Failed" };
  const context = vm.createContext({ document, STATUS, STATUS_LABELS, $: () => progress });
  vm.runInContext(`${render}\nthis.run = renderRecruitmentProgress;`, context);
  for (const [status, current] of [[100010000, 1], [100010001, 1], [100010002, 2],
    [100010003, 3], [100010004, 4], [100010005, 4], [null, -1], [999999, -1]]) {
    context.run(status);
    assert.equal(progress.children.length, 5);
    progress.children.forEach((step, index) => {
      const state = current < 0 ? "unknown" : index < current ? "completed" :
        index === current ? "current" : "pending";
      assert.equal(step.className, `recruitment-step recruitment-step--${state}`);
      assert.equal(step["aria-current"] === "step", index === current);
      if (index === current) assert.match(step.textContent, new RegExp(STATUS_LABELS[status]));
    });
  }
});
