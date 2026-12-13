# Instructions for AI Agents

This repository governs BSO-RS-Support, a planned Power Platform replacement for ATSugg. Do not infer that a design is deployed or that tenant prerequisites have been met.

## Required reading

Before any task, read these in order:

1. [docs/PROJECT_CONTEXT.md](docs/PROJECT_CONTEXT.md)
2. [docs/CURRENT_STATE.md](docs/CURRENT_STATE.md)
3. [MASTER_PRODUCTION_RULES.md](MASTER_PRODUCTION_RULES.md)
4. [WORKFLOW.md](WORKFLOW.md)

Then inspect only the relevant specialized design, requirement, security, integration, ALM, migration, or test documents.

## Required preflight

Use the [minimum necessary security and acceptance policy](docs/MINIMUM_SECURITY_AND_ACCEPTANCE.md). For already-authorized work, reuse verified evidence and proceed directly with the smallest relevant change and focused validation. Do not repeat preflight, inventories, approvals, or successful unchanged tests. Obtain explicit approval only when the task requires a material architecture/product decision or exceeds its authorized scope. Preserve essential native authorization, data protection and transactional integrity; do not bypass applicable external restrictions.

## Execution preference (owner direction)

- Target the existing BSO-RS-Support model-driven AppModule `srapp` in Solution `os_sr_bso_rs_support`, not Recruitment Candidate Pipeline. Use the existing Candidate Console route and its Round 1 Availability Custom Page. Confirm the app identity before navigating or editing. Owner prefers Claude Sonnet selected explicitly in local VS Code Agent mode, not Copilot Fusion; preserve existing approved MCP/browser tooling and permissions.

- All ATSSug Power Platform implementation, Studio/Flow editing and authorized runtime acceptance must target the existing LMV IT environment (VN LMV IT). Do not switch to DEV, Sandbox or another environment without explicit owner direction. This target choice does not grant additional access or supersede applicable execution restrictions. Keep private environment identifiers outside public Git.

- Free/Busy is the sole P0 focus until live acceptance. Do not divert to unrelated UI/UX or security refactoring.
- For Power Apps Studio and Power Automate, prefer the existing authenticated local Windows Execution Agent with Playwright for deterministic browser operations and Computer Use for visual/editor interaction. Use supported tool capabilities, not a cloud checkout lacking the required session.
- Prefer actual execution over manual handoff when tools are available and the action is permitted. If one UI tool cannot operate a control, use the other for a permitted operation. Do not switch tools or identities to circumvent an execution or data-use restriction.
- Keep project-specific gates and duplicate checks at the lowest necessary level. Preserve applicable native permissions, external restrictions, and evidence of actual outcomes. If execution is genuinely blocked, state the exact dependency once and avoid repetitive blocked attempts.

## Guardrails

- Treat Dataverse as production authority for candidate business state. Critical transitions must use an approved Dataverse business operation.
- Preserve the canonical workflow and fail-closed scheduling/email rules in [MASTER_PRODUCTION_RULES.md](MASTER_PRODUCTION_RULES.md).
- Separate application authorization from Microsoft 365 connector identity; never silently impersonate a BSO through a fixed Flow owner connection.
- Use synthetic data for synthetic DEV/lifecycle/booking tests. For bounded NORMAL read-only advisory Free/Busy, synthetic calendar content is not a project requirement: use only the explicitly authorized TA/Room resources, existing caller/resource permissions and connections, and minimized availability results, consistent with [the owner-approved test-data decision](docs/PRODUCT_DECISIONS.md#normal-advisory-freebusy-test-data-decision-owner-approved-2026-12-12) and [minimum security policy](docs/MINIMUM_SECURITY_AND_ACCEPTANCE.md). Honor any applicable organizational or execution-environment restrictions; this project rule does not override them. Never add secrets, real tenant identifiers, candidate PII, CVs, real mailbox addresses, raw calendar data, or production connector URLs to the repository.
- Do not create fake exports, flows, tables, test results, environment configuration, or deployment claims.
- Keep ATSugg intact until migration acceptance and cutover approval.
- Update the appropriate documentation when an approved design or status changes. Use relative Markdown links and distinguish current implementation, approved requirement, proposal, dependency, and open decision.
- Do not commit, push, connect to a tenant, or provision resources unless explicitly authorized.
