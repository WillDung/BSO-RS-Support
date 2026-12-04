# UI/UX Guidelines

**Status:** Candidate Console WebResource source exists locally. The enterprise styling below is a source-only proposal, not evidence of publication or live acceptance; see [Current State](CURRENT_STATE.md).

## Candidate Console design system

The native HTML/CSS/JavaScript console uses Segoe UI with Arial and sans-serif fallbacks. Its light palette uses background `#F5F7FB`, surface `#FFFFFF`, alternate surface `#F8FAFC`, borders `#DBE3EF` / `#C8D4E3`, text `#0F172A`, secondary text `#475569`, muted text `#64748B`, and primary `#2563EB` (hover `#1D4ED8`, selected surface `#DBEAFE`). Semantic soft/text pairs are success `#DCFCE7` / `#166534`, warning `#FEF3C7` / `#92400E`, error `#FEE2E2` / `#991B1B`, and info `#DBEAFE` / `#1E40AF`. Text and control state, not color alone, must convey meaning.

Use 14px base text, 24px page titles, 18px section titles and 16px card titles at weight 600; secondary text is 13px and captions 12px. Prefer 4/8/12/16/24/32px spacing, 24px workspace padding, 16–24px card padding, 8–12px card radii, 36–40px controls, and a visible 2px focus ring. Respect reduced-motion preferences.

The existing model-driven shell supplies navigation. On wide screens the candidate list and selected detail share the workspace; at smaller iframe widths they stack and the table scrolls within its own container. Forms retain their existing contract, reference gating and validation. Scheduling must continue to distinguish manual entry from provider-backed availability, and must not depict unverified results as available or imply that automatic booking is enabled. Preserve uncertainty and reconciliation messages rather than retrying writes.

This source-only styling does not change authorized projections, business operations, provider trust or deployment scope. Concurrent Console runtime changes require integration and cache-token verification before any separately approved release.

Candidate status badges use text as well as color: Need Call is amber, Answered indigo, Waiting blue, Scheduled green, and Candidate Failed red. The activity timeline uses only dated entries already returned for Call Log, Status History and Round 1 schedules; the existing history tables remain available. No calendar booking is inferred from a schedule record.

### Integration boundary

On 2026-12-04 the inspected draft heads were #36 `02d14878582b0cc04e3703a5e5573a5681848fc0`, #46 `bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8`, and #48 `3052cabcb032c3231e811e3e1fa083ebabd394e0`. Both #46 and #48 change Console HTML, JavaScript and `docs/CANDIDATE_CONSOLE_PHASE_2_2D_LOCAL_MANIFEST.json`; this presentation branch changes HTML, JavaScript and CSS. #48 records #46 as a 47-path source overlay, so applying both whole diffs would duplicate work. #47 is the runtime parent issue; #49, #50, #51, #53 and #55 are workstream issues. The related draft PR heads inspected were #52 `1e9d7995e5aa00cf50254bf5a01d3685d2d5059d`, #54 `047bc0a34ba9ef6db5fff08272fd6fac1b2f4514`, #56 `a599f25beced3699cd955cf112c073332dcdff68`, #57 `c9af6b1e762c2d7ee76bf5fb1181d05059719c84`, and #58 `4d108779d9efd41293b91ed42ab66aab7b4590c1`. Recheck heads before integration.

For an isolated integration rehearsal, fetch the selected PR refs into a disposable workspace, compare each head against its recorded base with `git diff --name-status <base> <head>` and inspect the shared HTML, JavaScript and manifest diffs with `git diff <base> <head> -- solutions/CandidateConsole/WebResources/os_/bso/candidate-console.html solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js docs/CANDIDATE_CONSOLE_PHASE_2_2D_LOCAL_MANIFEST.json`. Verify the #46 overlay and #48 incremental changes first; combine bindings semantically rather than replacing whole files. Preserve gates, IDs, uncertainty handling and operation contracts. Recalculate the HTML cache tokens from the final CSS and referenced JavaScript bytes and create separately approved local evidence for the combined bytes, without rewriting historical manifests. Run the existing booking, scheduling, isolation and presentation suites on that exact combined source.

The DEV change-set builder stages HTML, environment, policy, main JavaScript and availability JavaScript, but not CSS. The portable builder validates three JavaScript cache tokens and is pinned to historical source roots; neither establishes a release package for these combined changes. Approved packaging, current schema and metadata exports, identity bindings, worker registration, connector verification and combined-source validation remain release gates. This is not a deployment authorization or an integration pass.

**Isolated rehearsal, 2026-12-04:** A disposable `/tmp` archive of #48 `3052cabcb032c3231e811e3e1fa083ebabd394e0` was combined with the committed UI source `f0b055e94752a53c8486b695e87a8050a3fd3cdc` using `git merge-file` against base `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba` for the Console HTML, JavaScript and CSS. HTML had one cache-reference conflict, JavaScript had one `bindEvents` conflict, and CSS merged without a conflict. For this rehearsal only, both `bindRound1BookingEvents()` and `bindInlineValidation()` were retained, and the HTML cache prefixes were recomputed from the combined bytes. No historical manifest was changed. The relevant test command was `node --test tests/CandidateConsoleActivity.test.cjs tests/CandidateConsolePresentation.test.cjs tests/CandidateConsoleBookingApi.test.cjs tests/CandidateConsoleBookingContext.test.cjs tests/CandidateConsoleScheduling.test.cjs tests/CandidateConsolePolicy.test.cjs tests/CandidateConsoleIsolation.test.cjs`: **114 passed, 3 failed, 0 skipped**. Failures were the booking-context stale-selection expectation, the Linux isolation-test import, and the frozen Phase 2.2D source-byte pin. In particular, the stale-selection expectation must be resolved semantically rather than dismissed as a cache conflict. This rehearsal did not include subsequent UI changes or runtime #58 `fe50588440885c76c7dfaa21538ae63aacbccd29`, and is not an integration or release pass. Repeat against current chosen heads and final UI bytes before any release decision.

## Operating experience

Build a calm, enterprise-grade, data-dense operations console optimized for repeated BSO work. Use Model-driven App conventions by default and keep navigation predictable. Prioritize candidate queues, sortable/filterable tables, search, candidate status visibility, and direct access to candidate history and current actions. Avoid marketing-style landing pages and decorative card-heavy layouts.

## Candidate and scheduling clarity

Candidate detail should make ownership, assigned TA, status, CV URL availability, linked LEGO Career, recent calls, interview rounds/results, visitor records, and relevant audit history scannable. Make allowed next actions and blocked prerequisites explicit. Scheduling views must distinguish online/offline, time zone, TA and room availability evidence, attendees, booking state, and unresolved cancellation/reconciliation.

## Interaction and accessibility

Use Model-driven forms/views and standard accessible controls where sufficient. Use a Custom Page only when a complex workflow (for example, scheduling) cannot be made clear and efficient through standard patterns; document the justification. Support keyboard navigation, visible focus, accessible names, sufficient contrast, predictable tab order, and screen-reader-relevant status/errors. Do not rely on color alone.

Provide stable loading, empty, validation, success, failure, and indeterminate states. Never present an external action as complete merely because a Flow started. Keep responsive text within controls and avoid layout shifts when state changes.

## Design constraints

Do not assume React/Tailwind tokens map directly to Power Apps. Follow accessible Microsoft platform conventions and approved organizational design standards. Avoid exposing salary, contact information, CV links, or message snapshots to users without authorization. See [Security Model](SECURITY_MODEL.md) and [Acceptance Criteria](ACCEPTANCE_CRITERIA.md).
