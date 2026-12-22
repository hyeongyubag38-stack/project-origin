# PROJECT ORIGIN — Repository development instructions

Scope: repository-wide. Follow user instructions and preserve existing working implementations. Read README.md, docs/PROBLEM_REGISTER.md, docs/ROADMAP_2.0.md, docs/PROJECT_STATE.md and the relevant sections of docs/DEVELOPMENT_LOG.md before making project changes. Verify the latest main and relevant actual code/tests.

## Mandatory issue and resolution tracking (user decision, 2026-12-22)
- Identify the stable ORG-* issue/risk IDs in docs/PROBLEM_REGISTER.md before implementing or testing a fix. If new, add the next unused ID in the appropriate group. Distinguish real defects/limitations, unknown causes, pending validation, and hypothetical risks.
- At discovery, implementation, failed test, verification, recurrence or scope change: update the register row and append a dated entry using its resolution template (symptom/impact, reproducible conditions, confirmed vs suspected cause, proposed or actual change, baseline and technical SHA/PR, commands/CI/log links, measured results, limitations and regression/next step). Preserve old attempts, failing results and history. Never delete or reuse existing IDs; mark a risk observed only with evidence. For multiple changes, link related IDs.
- Include relevant issue IDs in commit messages or the development log; append relevant technical SHA and verification evidence to docs/DEVELOPMENT_LOG.md. Keep PROJECT_STATE/ROADMAP current when progress or priorities change.
- Do not label a fix verified without evidence. Separate model/software tests, RTL simulation, synthesis estimates, physical board results and speculative performance. No actual clock/power/throughput claims from simulation alone. Keep reference/cache prep and end-to-end timing distinct. Preserve original tests and regression baselines; additional tests should target observed failure modes and boundary cases.
- Commit project artifacts and updated records to authorized GitHub repository, verify remote state, and report any failed or unverified step. If a fix is implemented but not tested yet, record verification pending and follow up when actual logs arrive. Do not claim automatic monitoring or backup of off-session activity.
- Exclude private conversation originals, secrets, personal identifiers and unlicensed external material from public repository. Refer to source records without copying restricted material.

## Current next task
F01 Python operator fusion benchmark as defined in ROADMAP_2.0. Relevant risks ORG-RISK-001/002/003 and ORG-VAL-003; ESP32 serial follow-up ORG-ESP-014. Do not change existing RTL/firmware baselines for documentation-only tasks.
