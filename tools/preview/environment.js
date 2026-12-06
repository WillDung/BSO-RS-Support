"use strict";
// The HTTPS identity is a non-routable policy fixture, not the loopback server or a tenant.
Object.defineProperty(window, "BsoRsCandidateConsoleConfiguration", {
  value: Object.freeze({
    mode: "PROD", environmentId: "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
    organizationId: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    organizationUrl: "https://preview.invalid", candidateCoreEnabled: true,
    syntheticDataOnly: false, candidateOperationMode: "BsoSynthetic",
    normalModeEnabled: false, devDirectWriteFallbackEnabled: false, diagnosticsMode: "OFF"
  })
});
