# UI/UX Guidelines

**Status:** Candidate Console WebResource source exists locally. The enterprise styling below is a source-only proposal, not evidence of publication or live acceptance; see [Current State](CURRENT_STATE.md).

## Candidate Console design system

The native HTML/CSS/JavaScript console uses Segoe UI with Arial and sans-serif fallbacks. Its light palette uses background `#F5F7FB`, surface `#FFFFFF`, alternate surface `#F8FAFC`, borders `#DBE3EF` / `#C8D4E3`, text `#0F172A`, secondary text `#475569`, muted text `#64748B`, and primary `#2563EB` (hover `#1D4ED8`, selected surface `#DBEAFE`). Semantic soft/text pairs are success `#DCFCE7` / `#166534`, warning `#FEF3C7` / `#92400E`, error `#FEE2E2` / `#991B1B`, and info `#DBEAFE` / `#1E40AF`. Text and control state, not color alone, must convey meaning.

Use 14px base text, 24px page titles, 18px section titles and 16px card titles at weight 600; secondary text is 13px and captions 12px. Prefer 4/8/12/16/24/32px spacing, 24px workspace padding, 16–24px card padding, 8–12px card radii, 36–40px controls, and a visible 2px focus ring. Respect reduced-motion preferences.

The existing model-driven shell supplies navigation. On wide screens the candidate list and selected detail share the workspace; at smaller iframe widths they stack and the table scrolls within its own container. Forms retain their existing contract, reference gating and validation. Scheduling must continue to distinguish manual entry from provider-backed availability, and must not depict unverified results as available or imply that automatic booking is enabled. Preserve uncertainty and reconciliation messages rather than retrying writes.

This source-only styling does not change authorized projections, business operations, provider trust or deployment scope. Concurrent Console runtime changes require integration and cache-token verification before any separately approved release.

Candidate status badges use text as well as color: Need Call is amber, Answered indigo, Waiting blue, Scheduled green, and Candidate Failed red. The activity timeline uses only dated entries already returned for Call Log, Status History and Round 1 schedules; the existing history tables remain available. No calendar booking is inferred from a schedule record.

### Integration boundary

The inspected heads of PRs #46 (`bf0cff9`) and #48 (`3052cab`) also modify Console HTML and JavaScript; #48 additionally changes a local manifest. PR #36 (`02d1487`) supplies booking behavior and tests. These heads may advance. On an isolated integration branch, compare the complete diffs at the selected heads, combine the approved booking bindings with the presentation and activity changes without replacing whole files, and preserve the existing gates, IDs, uncertain-outcome handling and operation contracts. Recalculate HTML cache tokens from the final CSS and referenced JavaScript bytes, then run the offline Console booking, scheduling, isolation and presentation tests on the combined source. The existing DEV change-set builder does not stage CSS and is not sufficient for this release. Produce separately approved release evidence; do not rewrite historical manifests or treat this guidance as deployment authorization.

## Operating experience

Build a calm, enterprise-grade, data-dense operations console optimized for repeated BSO work. Use Model-driven App conventions by default and keep navigation predictable. Prioritize candidate queues, sortable/filterable tables, search, candidate status visibility, and direct access to candidate history and current actions. Avoid marketing-style landing pages and decorative card-heavy layouts.

## Candidate and scheduling clarity

Candidate detail should make ownership, assigned TA, status, CV URL availability, linked LEGO Career, recent calls, interview rounds/results, visitor records, and relevant audit history scannable. Make allowed next actions and blocked prerequisites explicit. Scheduling views must distinguish online/offline, time zone, TA and room availability evidence, attendees, booking state, and unresolved cancellation/reconciliation.

## Interaction and accessibility

Use Model-driven forms/views and standard accessible controls where sufficient. Use a Custom Page only when a complex workflow (for example, scheduling) cannot be made clear and efficient through standard patterns; document the justification. Support keyboard navigation, visible focus, accessible names, sufficient contrast, predictable tab order, and screen-reader-relevant status/errors. Do not rely on color alone.

Provide stable loading, empty, validation, success, failure, and indeterminate states. Never present an external action as complete merely because a Flow started. Keep responsive text within controls and avoid layout shifts when state changes.

## Design constraints

Do not assume React/Tailwind tokens map directly to Power Apps. Follow accessible Microsoft platform conventions and approved organizational design standards. Avoid exposing salary, contact information, CV links, or message snapshots to users without authorization. See [Security Model](SECURITY_MODEL.md) and [Acceptance Criteria](ACCEPTANCE_CRITERIA.md).
