# Layered DDD Remediation

**Document status:** ACTIVE

**Verification state:** PASS

## REV-H1 — Branch workflow orchestration in Infrastructure

The former Active Record owner/Brand adapter coordinated Branch creation, operational onboarding, audit evidence and transaction scope. This inverted ADR-0011 by giving Infrastructure an Application use case.

The corrected dependency direction is:

`Presentation/composition → Brand Management Application use case → narrow ports → Infrastructure adapters`

`BrandManagement::Application::UseCases::ManageOwnerBrand` now owns the workflow and atomicity. Demonstrated ports separate the Branch directory, onboarding repository, audit log and unit of work. Infrastructure performs persistence/mapping only. `ActiveRecordUnitOfWork` supplies one transaction without knowing business workflow. Rollback integration coverage proves Branch, onboarding profile and audit evidence succeed or fail together.

## REV-H2 — Active Record leakage through Platform ports

Platform Administration Application previously received Active Record identities and navigated persistence associations for recovery credentials and sessions.

The corrected `TargetAdministrationDirectory` returns immutable Application-owned snapshots:

- `RootIdentitySnapshot`;
- `RootRecoveryCredentialSnapshot`;
- `RootSessionSnapshot`;
- `OwnerIdentitySnapshot` and assignment snapshots.

`PlatformTargetAdministrationDirectory` owns Active Record queries, ordering and mapping. Application workflows depend only on contracts and can be tested with fakes. Source guards reject Active Record constants/association navigation in the Application path.

## REV-M1 — Runtime configuration in Identity Application

Owner administration no longer constructs provider configuration or reads secret-bearing environment variables. It consumes one `IntegrationConfigurationSnapshot` through the `IntegrationConfiguration` port. The Infrastructure/composition adapter evaluates notification-provider readiness; Application receives only the status needed for its use case.

## REV-L1 — Oversized workflows

Public workflow interfaces were preserved while cohesive implementation families were extracted:

- Owner workflow: Branch/integration operations and workforce operations.
- Platform workflow: directory operations and support-access operations.
- Governance lifecycle and Root governance are explicit use cases rather than dispatch branches.

The split is behavior-preserving and contains real responsibility boundaries; it does not add speculative empty layers or rename the repository's top-level Bounded Context namespaces.

## Guards and results

- `bundle exec packwerk check`: no offenses and no stale violations across 1,481 inspected files.
- `bundle exec packwerk validate`: successful.
- `bin/rails zeitwerk:check`: all good.
- RuboCop: 1,497 files, no offenses.
- Architecture/source guards and fake-port tests pass in the 1,226-example Rails suite.
- No Packwerk exclusions or relaxed dependency rules were added to hide these corrections.
- Searches and architecture tests confirm no active Organization tenant/authorization authority was reintroduced and Permission Profiles remain the single workforce authority.

**Finding closure:** REV-H1, REV-H2, REV-M1 and REV-L1 are CLOSED.
