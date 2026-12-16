# Layered DDD and Dependency Remediation

**Document status:** ACTIVE

## PM-H3 — Platform Application outward dependencies

The Platform Administration workflow formerly read `Rails.configuration`, `ENV`, and an outer
composition constant. The remediation introduces:

- `Platform::Administration::Application::Ports::RuntimeConfiguration`;
- immutable `Platform::Administration::Application::Contracts::RuntimeSettings`; and
- `PlatformAdministrationRuntimeConfiguration` in composition, which adapts framework/runtime values
  and notification health outside Application.

Application now requests one runtime snapshot through its inward-owned port. It does not know Rails,
process environment, or the composition class.

## PM-H4 — Identity to Brand Management Infrastructure

Identity persistence formerly locked `BrandManagement::Infrastructure::Persistence::BrandRecord`
directly. Identity now owns a narrow `Identity::Application::Ports::BrandDirectory` contract.
`IdentityBrandDirectory` composes that contract with the existing Brand Management Application
platform-directory use case. Root admission remains coordinated at the composition boundary and does
not manipulate another context's record class.

Brand eligibility, current assignment state, transaction boundaries, locking, and audit provenance
remain behaviorally covered. No speculative repository wrapper or duplicate Brand aggregate was added.

## Dependency enforcement

`i1_dependency_spec.rb` now recursively scans all Ruby files under Brand Management, Identity, and
Platform Application roots, including extracted workflow modules. It rejects Active Record,
ApplicationRecord, Devise, Rails, PostgreSQL driver, ENV, and composition references. Dedicated guards
also scan the complete Platform Administration Application root and the complete Identity context for
Brand Management Infrastructure references.

Results:

- focused architecture run: 13 examples, 0 failures;
- Packwerk check: 1,493 files, no offenses and no stale violations;
- Packwerk validation: successful;
- Zeitwerk eager load: passed;
- RuboCop: 1,509 files, no offenses; and
- full Rails suite: 1,237 examples, 0 failures.

The package dependency declarations were not weakened. Composition remains the cross-context wiring
location; Domain rules remain framework-free; Application owns the ports and use-case semantics;
Infrastructure implements technical mechanisms.

## PM-L1 boundary

The Owner administration facade still presents one stable operation entry point backed by cohesive
branch/integration, workforce, banking, and support modules. Admission no longer passes through this
facade and the touched modules have no hard boundary violations. Replacing the stable facade with a
new router or multiple controller contracts would be an unrelated, high-churn architectural change
without a demonstrated behavior seam. Its breadth is retained as a Low maintainability residual, not
misreported as a completed decomposition.
