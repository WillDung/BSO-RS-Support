"use strict";

const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const executable = path.join(__dirname, "..", "AvailabilityQuerySdk", "bin", "Debug", "net48",
  "AvailabilityQuerySdk.Tests.exe");

function assertGuardAvailable() {
  if (!fs.existsSync(executable)) {
    throw new Error("Build tests/AvailabilityQuerySdk/AvailabilityQuerySdk.Tests.csproj before integration tests.");
  }
  if (process.platform !== "win32") {
    const runtime = spawnSync("mono", ["--version"], { encoding: "utf8", timeout: 30000 });
    if (runtime.error || runtime.status !== 0) {
      throw new Error("Mono is required to run the net48 Availability Query guard bridge on this platform.");
    }
  }
}

function invokeGuard(input) {
  assertGuardAvailable();
  const command = process.platform === "win32" ? executable : "mono";
  const args = process.platform === "win32" ? ["--calendar-bridge"] : [executable, "--calendar-bridge"];
  const result = spawnSync(command, args, {
    input: JSON.stringify(input), encoding: "utf8", timeout: 30000, maxBuffer: 1024 * 1024
  });
  if (result.error && result.error.code === "ENOENT" && process.platform !== "win32") {
    throw new Error("Mono is required to run the net48 Availability Query guard bridge on this platform.");
  }
  if (result.error || result.status !== 0) {
    throw new Error("The offline Availability Query guard bridge failed; run its focused SDK tests.");
  }
  let output;
  try {
    output = JSON.parse(result.stdout);
  } catch {
    throw new Error("The offline Availability Query guard bridge did not return JSON.");
  }
  if (!output || typeof output.accepted !== "boolean") {
    throw new Error("The offline Availability Query guard bridge returned an invalid envelope.");
  }
  return output;
}

module.exports = { assertGuardAvailable, invokeGuard };
