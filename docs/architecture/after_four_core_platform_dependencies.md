# AFTER FOUR — Core platform dependencies

**Document status:** ACTIVE

**Implementation state:** Integrated on `feat/platform-gem-integrations`; production Redis and Sidekiq activation not authorized

**Owner:** AFTER FOUR platform maintainers

**Last reconciled:** 2026-12-03

**Scope:** Dependency decisions, application integration conventions and activation boundaries for pagination, Redis caching, background jobs, Rails locale data and JSON

This document is the architecture detail assigned by the [Architecture and ADR index](after_four_architecture_and_adr_index.md). It records source integration, not proof that an external Redis service, Sidekiq worker or production cutover exists. [ADR-0007](adr/0007-background-jobs-and-outbox.md) continues to select Solid Queue; staged Sidekiq support does not supersede that accepted decision.

Primary-source research and release evidence are recorded in [Core platform dependency research](../research/after_four_core_platform_dependency_research.md).

## Dependency inventory

| Capability | Direct dependency and constraint | Resolved version | Decision |
|---|---|---:|---|
| Active Record page/offset pagination | `kaminari-activerecord ~> 1.3.3` | `1.3.3` | Use only the Active Record component. `kaminari-core 1.3.3` is transitive; Action View and the full meta-gem are unnecessary for this API backend. |
| Rails Redis cache | `redis ~> 6.1.1` | `6.1.1` | Supply the supported `RedisCacheStore` client. Application code uses `Rails.cache`, not an unmanaged Redis client. |
| Staged background backend | `sidekiq ~> 8.1.7` | `8.1.8` | Make the Sidekiq-maintained Rails 8.1 Active Job adapter available. Solid Queue remains active by default. |
| Rails locale data | `rails-i18n ~> 8.1.0` | `8.1.1` | Supply maintained Rails 8.1 English and Vietnamese framework locale data. |
| JSON | no direct declaration | `json 3.1.0` | Keep the Ruby default/transitive dependency. Active Support and Sidekiq already require it; no alternate engine is justified. |
| Redis protocol/pooling | no direct declaration | `redis-client 0.31.0`; `connection_pool 3.0.2` | Their owning gems manage these implementation dependencies and pools. |
| Native Redis driver | deferred | none | Add `hiredis-client` only if production-like measurements prove a material need on every supported target. |

These are technical capability dependencies. They do not own authorization, Organization/Branch scope, business state, money, audit evidence or other Domain rules.

## Transitive lockfile security updates

The lockfile records `crass 1.0.10` (up from `1.0.8`) as the resolver-selected
transitive dependency of `loofah 2.25.3`, which is used by Rails' HTML
sanitizer. This is a lockfile-only maintenance update: `crass` is not a direct
application dependency and no source code or runtime capability depends on its
API. The update keeps the resolved sanitizer dependency on the maintained
release selected by Bundler while preserving the existing direct Gemfile
constraints. Reviewers should verify the committed `backend/Gemfile.lock`
against the repository's Bundler version; no production deployment or service
activation is implied by this lockfile change.

## Pagination convention

`Platform::Pagination::Application::PageRequest` is the framework-independent input contract:

- page defaults to `1` and is bounded to `1..10_000`;
- page size defaults to `25` and is bounded to `1..100`;
- decimal boundary strings are normalized; blank, fractional, negative, zero, nil and oversized values fail closed; and
- the object is immutable.

`Platform::Pagination::Application::Page` is the immutable result contract. It owns copied, frozen items plus explicit `page`, `per_page`, `total_count` and `total_pages` metadata. `Platform::Pagination::Infrastructure::ActiveRecordPageReader` is the demonstrated Kaminari adapter. It accepts only an `ActiveRecord::Relation`, requires the caller to provide an explicit deterministic order, applies the bounded request before materialization and returns the Application contract.

Choose pagination by query semantics:

| Query | Convention |
|---|---|
| Finite administrative/reporting list with deterministic order and acceptable offset cost | Bounded Kaminari page/offset pagination |
| High-volume or frequently changing operational stream where drift/deep scans matter | Opaque keyset/cursor pagination |
| Genuinely small enumeration with a hard business bound | No pagination; retain and test the bound |

The five POS 2B endpoints retain their authenticated, Branch-bound opaque keyset cursors. This integration neither changes those endpoints nor makes offset pagination their replacement.

## Redis service boundaries

| Role | Environment variable | Durability and failure policy |
|---|---|---|
| Rails cache | `REDIS_CACHE_URL` | Performance-only data. Reads degrade to misses and writes are dropped through `RedisCacheStore` fail-safe behavior. It must never authorize or become business truth. |
| Security rate limits | `REDIS_SECURITY_URL` | Ephemeral, distributed abuse counters only. Production requires an explicit dedicated service; connection/increment failure returns the over-limit sentinel and denies the protected request rather than falling back to process memory. |
| Sidekiq queue | `REDIS_SIDEKIQ_URL` | Durable queue role. Enqueue/connection failure remains visible; there is no memory, inline or cache-Redis fallback. |

The configuration rejects a Sidekiq selection without its URL and rejects cache and queue URLs resolving to the same host/port, including different logical database paths. The security store is a separately named capability and must not be reused as cache or queue storage. Use separately controlled services/instances with independent identities, memory, eviction, persistence, availability and access policies.

Configured cache behavior:

- Test always uses `:null_store`, even if a process environment contains a Redis URL.
- Development uses `:memory_store` without a URL and `RedisCacheStore` only when explicitly configured.
- Production uses `:null_store` when no cache URL is configured. This is an explicit disabled state, not a false durability claim.
- Redis cache configuration uses an environment-specific `after_four:<environment>:cache` namespace; one-second connect/read/write timeouts; one bounded reconnect attempt; and an error reporter that records operation/fallback type without URL, credentials, key or cached value.

Cache data must be safely disposable and must not hold the only copy of permissions, role/employee assignments, Branch access, sessions, audit evidence, orders, payments, inventory or another authoritative value. Security-sensitive caching requires a separately reviewed freshness and invalidation design.

Production service prerequisites remain external: TLS and server identity, authentication/secret injection, least-privilege network policy, cache `allkeys-*` eviction, non-evicting queue memory policy, security-counter memory/availability policy, persistence/backup decisions, capacity, latency/error/eviction/backlog/dead-job telemetry, alert ownership and incident/runbook validation. The local production-proof topology provisions an isolated disposable security Redis only; it is not evidence of a Production service or credential.

## Background jobs

### Current and staged states

`ACTIVE_JOB_QUEUE_ADAPTER` accepts only `solid_queue` or `sidekiq` and defaults to `solid_queue`. Test overrides it with the Rails `:test` adapter. Selecting `sidekiq` requires `REDIS_SIDEKIQ_URL`; invalid or shared Redis configuration prevents boot. Both Sidekiq client and server receive the dedicated URL, a five-second network timeout and one bounded reconnect attempt.

`config/sidekiq.yml` stages concurrency `5`, a weighted `default` queue and a lower-weight `platform_low` queue. A worker would be started separately, after activation approval, with:

```bash
bundle exec sidekiq -C config/sidekiq.yml
```

The web process does not start a worker. No Sidekiq Web route is mounted. Future Web UI access requires trusted administrator authentication/authorization, private network exposure, CSRF/session review and separate authorization. Scheduler, cron, uniqueness and workflow extensions remain absent because no approved requirement exists.

### Job contract

Application jobs are preferred. A native `Sidekiq::Job` is justified only by a documented Sidekiq-specific capability that Active Job cannot safely express. Domain and Application code do not depend on Sidekiq; job entry points live in Infrastructure, stay thin and invoke authorized Application use cases.

Job arguments are JSON-compatible primitives and stable identifiers, never Active Record instances, caller-supplied authority or serialized trusted actor context. A job with business effects must reload authoritative state, revalidate applicable authority/state at execution time, be idempotent under at-least-once delivery and declare bounded retry/dead behavior. Expected business rejection is not an infrastructure retry.

`Platform::BackgroundJobs::Infrastructure::IntegrationProbeJob` is the only new job. It accepts one UUID string, uses `platform_low`, returns the identifier, touches no database or external service and retains at most five backtrace lines across three Sidekiq retries. Its enqueue, JSON serialization, isolated execution and malformed-input failure are tested through Active Job.

### Solid Queue transition gate

Sidekiq is installed and configurable, not production-activated. A change from Solid Queue requires measured need, a superseding ADR and a separately approved cutover that:

1. inventories every queued, scheduled, running and failed Solid Queue job plus every producer;
2. proves per-job serialization, idempotency, retry, dead-job and observability behavior on Sidekiq;
3. provisions and verifies the dedicated Redis service, worker topology, secrets, network policy and monitoring;
4. prevents dual enqueue, establishes an enqueue freeze/drain boundary and accounts for all in-flight jobs;
5. changes the adapter and deploys workers in a controlled window with an explicit rollback point; and
6. verifies queue drain, job outcomes and recovery before any Solid Queue retirement is proposed.

No Solid Queue gem, schema object, migration, worker command or deployment proof is removed by this work.

## Internationalization

Rails supports exactly `:en` and `:vi`, enforces the allowlist and uses English as the default. Missing Vietnamese framework/application copy falls back explicitly to English; a key absent from both locales retains Rails' visible `Translation missing` marker rather than being fabricated. `rails-i18n` supplies common Rails messages; project copy remains deliberate and reviewed. Request locale selection must be allowlisted and scoped with `I18n.with_locale`.

Locale choice cannot alter authorization, amount calculation, stored instants, canonical product names, audit facts or persisted business evidence. This dependency does not auto-translate the existing application or stored/user-entered content.

## JSON decision

The application keeps `json` transitive/default rather than duplicating it in `Gemfile`. The lock resolves `3.1.0`; Sidekiq requires `json >= 2.16.0`, and Rails/Active Support already exercises the standard JSON APIs. Regression tests cover `JSON` and `ActiveSupport::JSON` round trips. `Oj`, Yajl and other alternate engines are excluded absent a measured compatibility/performance requirement.

## Gem-first relationship

The repository-wide decision procedure is in [`AGENTS.md`](../../AGENTS.md#gem-first-engineering). It requires repository discovery, primary-source compatibility/maintenance/license/advisory research, a dependency-versus-internal comparison and a material dependency record before adoption. This document is the material decision record for the dependencies above; future additions belong in their owning architecture record rather than being appended here indiscriminately.

## Verification and non-guarantees

Source integration must pass lock consistency, focused integration specs, full RSpec and coverage, POS 2B cursor regressions, Ruby syntax, Zeitwerk, Packwerk, RuboCop, Brakeman, updated Bundler Audit, documentation validation and `git diff --check`.

Passing those checks proves repository behavior only. It does not prove a live Redis service, deployed worker, production traffic, capacity, availability, backup/recovery, monitoring, incident response, compliance or a completed Solid Queue cutover.
