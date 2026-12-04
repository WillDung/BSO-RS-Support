"use strict";

const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const executable = path.join(__dirname, "..", "AvailabilityQuerySdk", "bin", "Debug", "net48",
  "AvailabilityQuerySdk.Tests.exe");
const portableProject = path.join(__dirname, "..", "AvailabilityQueryOfflineBridge",
  "AvailabilityQueryOfflineBridge.csproj");
const portableAssembly = path.join(__dirname, "..", "AvailabilityQueryOfflineBridge", "bin",
  "Debug", "net8.0", "AvailabilityQueryOfflineBridge.dll");
let portableBuildAttempted = false;

function getPortableAssembly() {
  if (!portableBuildAttempted) {
    portableBuildAttempted = true;
    const build = spawnSync("dotnet", ["build", portableProject, "--configuration", "Debug",
      "-p:GeneratePackageOnBuild=false"], {
      encoding: "utf8", timeout: 120000, maxBuffer: 1024 * 1024
    });
    if (build.error || build.status !== 0 || !fs.existsSync(portableAssembly)) {
      throw new Error("The offline Availability Query bridge could not be built.");
    }
  }
  if (!fs.existsSync(portableAssembly)) {
    throw new Error("The offline Availability Query bridge is unavailable.");
  }
  return portableAssembly;
}

function invokeGuard(input) {
  const command = process.platform === "win32" ? executable : "dotnet";
  const args = process.platform === "win32"
    ? ["--calendar-bridge"] : [getPortableAssembly(), "--calendar-bridge"];
  const result = spawnSync(command, args, {
    input: JSON.stringify(input), encoding: "utf8", timeout: 30000, maxBuffer: 1024 * 1024
  });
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

module.exports = { invokeGuard };
