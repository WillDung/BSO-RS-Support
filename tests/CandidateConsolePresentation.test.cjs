"use strict";

const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");

const directory = path.join(__dirname, "..", "solutions", "CandidateConsole", "WebResources", "os_", "bso");
const html = fs.readFileSync(path.join(directory, "candidate-console.html"), "utf8");
const css = fs.readFileSync(path.join(directory, "candidate-console.css"), "utf8");

test("local template cache tokens match its referenced source resources", () => {
  for (const resource of ["candidate-console.css", "candidate-console-environment.js",
    "candidate-console-policy.js", "candidate-console.js"]) {
    const source = fs.readFileSync(path.join(directory, resource), "utf8").replace(/\r\n/g, "\n");
    const hash = crypto.createHash("sha256").update(source)
      .digest("hex").slice(0, 12);
    assert.ok(html.includes(`${resource}?v=${hash}`), `${resource} cache token`);
  }
});

test("workspace retains native actions, responsive detail layout and reduced motion", () => {
  for (const id of ["candidate-search", "candidate-status-filter", "candidate-rows",
    "candidate-previous-page", "candidate-next-page", "detail-panel", "candidate-form",
    "create-button", "close-detail"]) {
    assert.match(html, new RegExp(`id="${id}"`));
  }
  assert.match(html, /id="candidate-list-panel"/);
  assert.match(html, /id="recruitment-progress"/);
  assert.match(css, /grid-template-areas:\s*"profile call schedule"/);
  assert.match(css, /prefers-reduced-motion:\s*reduce/);
  assert.match(css, /\.table-wrap\s*\{[^}]*overflow-x:\s*auto/);
  assert.match(css, /\.history-grid\s*>\s*section\s*\{[^}]*min-width:\s*0/);
  assert.match(html, /Name and email are required/);
});
