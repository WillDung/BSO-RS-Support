"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const filename = path.join(__dirname, "helpers", "AvailabilityGuardBridge.cjs");
const source = fs.readFileSync(filename, "utf8");

function loadBridge(platform, { exists = true, monoAvailable = true } = {}) {
  const calls = [];
  const sandbox = {
    __dirname: path.dirname(filename),
    process: { platform },
    module: { exports: {} },
    require(name) {
      if (name === "node:fs") return { existsSync: () => exists };
      if (name === "node:child_process") return { spawnSync(command, args) {
        calls.push({ command, args });
        if (command === "mono" && args[0] === "--version") {
          return { status: monoAvailable ? 0 : 1 };
        }
        return { status: 0, stdout: '{"accepted":true}' };
      } };
      return require(name);
    }
  };
  vm.runInNewContext(source, sandbox, { filename });
  return { bridge: sandbox.module.exports, calls };
}

test("guard bridge invokes the net48 executable directly on Windows and through Mono on Linux", () => {
  for (const platform of ["win32", "linux"]) {
    const { bridge, calls } = loadBridge(platform);
    assert.equal(bridge.invokeGuard({}).accepted, true);
    const call = calls.at(-1);
    assert.equal(call.args.at(-1), "--calendar-bridge");
    if (platform === "win32") {
      assert.match(call.command, /AvailabilityQuerySdk\.Tests\.exe$/);
      assert.equal(call.args.length, 1);
    } else {
      assert.equal(call.command, "mono");
      assert.match(call.args[0], /AvailabilityQuerySdk\.Tests\.exe$/);
    }
  }
});

test("guard bridge reports missing executable or Mono before invoking the fixture", () => {
  assert.throws(() => loadBridge("linux", { exists: false }).bridge.assertGuardAvailable(), /Build tests/);
  assert.throws(() => loadBridge("linux", { monoAvailable: false }).bridge.assertGuardAvailable(), /Mono is required/);
});
