"use strict";

const http = require("node:http");
const fs = require("node:fs");
const path = require("node:path");

const assets = path.resolve(__dirname, "../../solutions/CandidateConsole/WebResources/os_/bso");
const routes = new Map([
  ["/", [path.join(__dirname, "index.html"), "text/html; charset=utf-8"]],
  ["/preview.css", [path.join(__dirname, "preview.css"), "text/css; charset=utf-8"]],
  ["/illustration.js", [path.join(__dirname, "illustration.js"), "text/javascript; charset=utf-8"]],
  ["/workspace.js", [path.join(__dirname, "workspace.js"), "text/javascript; charset=utf-8"]],
  ["/workspace.css", [path.join(__dirname, "workspace.css"), "text/css; charset=utf-8"]],
  ["/ClientGlobalContext.js.aspx", [path.join(__dirname, "fixture.js"), "text/javascript; charset=utf-8"]],
  ...["candidate-console.html", "candidate-console.css", "candidate-console-policy.js",
    "candidate-console.js", "candidate-console-availability.js"].map((name) =>
    [`/os_/bso/${name}`, [path.join(assets, name), name.endsWith(".html") ? "text/html; charset=utf-8" :
      name.endsWith(".css") ? "text/css; charset=utf-8" : "text/javascript; charset=utf-8"]]),
  ["/os_/bso/candidate-console-environment.js", [path.join(__dirname, "environment.js"), "text/javascript; charset=utf-8"]]
]);
const csp = "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; connect-src 'self'; " +
  "img-src 'self' data:; frame-src 'self'; frame-ancestors 'self'; base-uri 'none'; " +
  "form-action 'self'; object-src 'none'";

function createServer() {
  const server = http.createServer((req, res) => {
    const port = server.address().port;
    const origin = `http://127.0.0.1:${port}`;
    res.setHeader("Content-Security-Policy", csp);
    res.setHeader("X-Content-Type-Options", "nosniff");
    res.setHeader("Cache-Control", "no-store");
    res.setHeader("Referrer-Policy", "no-referrer");
    if (req.headers.host !== `127.0.0.1:${port}` ||
        (req.headers.origin && req.headers.origin !== origin) ||
        !["GET", "HEAD"].includes(req.method)) {
      res.writeHead(403).end(); return;
    }
    // Match raw paths, not normalized/decoded paths. Queries are only cache-busters.
    const raw = req.url.split("?")[0];
    if (raw === "/os_/bso/candidate-console.html" && req.headers["sec-fetch-dest"] !== "iframe") {
      res.writeHead(302, { Location: "/" }).end(); return;
    }
    const route = routes.get(raw);
    if (!route) { res.writeHead(404).end(); return; }
    fs.readFile(route[0], (error, data) => {
      if (error) { res.writeHead(500).end(); return; }
      res.writeHead(200, { "Content-Type": route[1], "Content-Length": data.length });
      res.end(req.method === "HEAD" ? undefined : data);
    });
  });
  return server;
}

if (require.main === module) {
  const port = process.env.PREVIEW_PORT === undefined ? 4178 : Number(process.env.PREVIEW_PORT);
  if (!Number.isInteger(port) || port < 0 || port > 65535) throw new Error("Invalid PREVIEW_PORT");
  const server = createServer();
  server.listen(port, "127.0.0.1", () => {
    console.log(`OFFLINE PREVIEW SYNTHETIC DATA: http://127.0.0.1:${server.address().port}/`);
    console.log("Memory only; simulated availability and booking only; no backend, email, or persistence. Ctrl+C to stop.");
    console.log("Synthetic names must start with Synthetic; email and optional CV URLs must use .invalid.");
    console.log("The Console PROD badges are a local policy simulation, not a production connection.");
  });
}
module.exports = { createServer };
