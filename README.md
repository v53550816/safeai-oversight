
SafeAI is a transparent, on-chain registry for risk forecasts related to public safety. It is designed to promote ethical oversight, documentation, and accountability without enabling opaque, unaccountable prediction systems. The contract stores forecasts, audit reviews, outcome reports, and basic fairness metrics while avoiding any cross-contract dependencies.

Key principles:
- Transparency-first: forecasts, parameters, and outcomes are public and immutable once recorded.
- Ethical oversight: community auditors can review forecasts for fairness, transparency, and privacy practices.
- Accountability: outcomes can be recorded to evaluate calibration and bias over time.
- Minimalism: no cross-contract calls or traits; just the core data structures and functions needed.

Core concepts:
- Forecasts: A forecast describes a risk prediction for a time-bounded target area with a confidence and model reference.
- Auditors: Principals that opt-in to provide oversight and reviews.
- Reviews: Structured auditor feedback on fairness, transparency, and privacy, with optional comments.
- Outcomes: Post-hoc outcomes that allow tracking calibration and simple aggregate bias stats.

Roles:
- Admin (contract deployer): may update certain configuration parameters (e.g., min approvals) and freeze/unfreeze submissions.
- Any principal: can submit forecasts (if submissions are not frozen) and report outcomes after the period.
- Auditors: can register and publish reviews.

Data recorded on-chain:
- Forecast metadata: area, timeframe, model hash, confidence (basis points), risk score, tags.
- Audit reviews: integer scores, labels, and comments.
- Outcomes: observed result and reference URI.
- Aggregate counters: per-forecast counts that enable simple derived metrics off-chain.

Ethical safeguards:
- Mandatory metadata fields (timeframes, model reference, justification hash) to prevent empty/ambiguous records.
- Public audit trail of reviews and labels (e.g., compliant / non-compliant).
- Freeze switch for submissions in case of abuse or misuse.

Local development
- Create contract: `clarinet contract new safeai-oversight`
- Check syntax: `clarinet check`
- No cross-contract calls or traits are used.

This repository includes:
- Clarinet project (Clarinet.toml, package.json, settings/)
- Contract in `contracts/`
- Documentation in `docs/` (PR description, title, and commit message templates)
