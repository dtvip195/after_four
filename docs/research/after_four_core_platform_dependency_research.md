# AFTER FOUR Core Platform Dependency Research

**Document status:** ACTIVE

**Research date:** 2026-12-03

**Repository baseline:** `3db46eec9f9c564924f67bdfde73da5b845021d5`
**Target branch:** `feat/platform-gem-integrations`

## Purpose and authority boundary

This record evaluates pagination, Redis-backed caching, background processing, locale data, and JSON dependencies for the current Rails backend. It supports a source-code dependency decision only. It does **not** authorize production activation, infrastructure provisioning, credential creation, migration of live jobs, network access, or removal of the existing Solid Queue implementation.

The findings use project files at the recorded baseline and primary sources owned by Rails, Ruby, RubyGems, and the relevant gem maintainers. Release versions and advisory status must be rechecked when the lockfile is next resolved or upgraded.

## Decision summary

| Capability | Decision | Gemfile constraint | Dependency status |
|---|---|---|---|
| Active Record pagination | Select the Active Record integration only | `gem "kaminari-activerecord", "~> 1.3.3"` | Direct; `kaminari-core` is transitive |
| Rails Redis cache client | Select the Rails-facing Redis API | `gem "redis", "~> 6.1.1"` | Direct |
| Background processing | Select the Sidekiq 8.1 release line | `gem "sidekiq", "~> 8.1.7"` | Direct; resolved `8.1.8`; production activation remains deferred |
| Redis protocol client | Do not add separately | None | Transitive through Sidekiq and `redis` |
| Redis connection pools | Do not add separately | None | Already transitive through Active Support; also required by Sidekiq |
| Native Redis driver | Defer | None | Add `hiredis-client` only after representative benchmarks demonstrate a need |
| Rails locale data | Select the Rails 8.1 release line | `gem "rails-i18n", "~> 8.1.0"` | Direct; resolved `8.1.1` |
| JSON | Do not add separately | None | Ruby default gem and already an Active Support dependency; Sidekiq also requires it |

These constraints intentionally stay within compatible release lines while allowing patch updates. The lockfile, not this research record, is the authority for the exact installed versions.

## Repository baseline

The backend currently declares Ruby `3.4.13` and Rails `8.1.4.1`. It uses Solid Queue `~> 1.7.2` as the application-wide Active Job adapter. Production does not configure Redis caching; development uses `:memory_store`, and test uses `:null_store`. Production enables I18n fallbacks, but the repository currently contains only `config/locales/en.yml` and does not explicitly constrain the available locales.

At the research baseline, the lockfile already resolves `connection_pool 3.0.2`, `i18n 1.15.2`, and `json 3.1.0` through Rails dependencies. A Ruby `3.4.13` runtime outside Bundler reports JSON `2.9.1` as a default gem, while `bundle exec` resolves the repository's locked JSON `3.1.0`. Therefore, a direct JSON declaration would not establish a capability that is currently missing.

## Pagination: Kaminari component selection

Kaminari is split into `kaminari-core`, `kaminari-activerecord`, and `kaminari-actionview`. The full `kaminari` gem is a convenience package for the Active Record and view integrations, while an API-only backend needs only the Active Record integration. The official repository documents support for Rails 8.1 and Ruby 3.4/4.0 and describes the component split ([Kaminari README](https://github.com/kaminari/kaminari)). RubyGems identifies `kaminari-activerecord` 1.3.3 as the current Active Record adapter, released on 2026-11-05 under the MIT license ([kaminari-activerecord 1.3.3](https://rubygems.org/gems/kaminari-activerecord/versions/1.3.3)); its core support is supplied by `kaminari-core`, also MIT-licensed ([kaminari-core 1.3.3](https://rubygems.org/gems/kaminari-core/versions/1.3.3)).

Decision: declare `kaminari-activerecord ~> 1.3.3`. Do not declare the full `kaminari` meta-gem or `kaminari-actionview`, because this Rails API has no server-rendered pagination views. Do not declare `kaminari-core` directly; it is an implementation dependency of the Active Record integration.

Pagination policy:

- Use page/offset pagination for finite administrative or reporting lists where stable ordering is explicit and deep-page performance is acceptable.
- Every endpoint must define a deterministic order, a conservative default page size, and an enforced maximum page size. Requested parameters are untrusted input and must be normalized before use.
- Prefer keyset/cursor pagination for high-volume, frequently changing operational streams where offset drift or deep scans would be unsafe.
- Do not paginate genuinely small, bounded enumerations solely for uniformity.
- Do not replace or reinterpret the established cursor contract of an existing endpoint as incidental dependency adoption.

## Redis dependency topology

### Rails caching

Rails documents `RedisCacheStore` with the high-level `redis` gem and access through `Rails.cache`. It recommends a dedicated cache Redis deployment with an eviction policy such as `allkeys-lfu`, low connection/read/write timeouts, error reporting, and recognition that failures degrade to cache misses or dropped writes ([Rails caching guide](https://guides.rubyonrails.org/caching_with_rails.html)). The API documentation explicitly warns not to mix cache data with persistent Redis data and describes automatic connection-pool wrapping and fault-tolerant cache reads/writes ([RedisCacheStore API](https://api.rubyonrails.org/classes/ActiveSupport/Cache/RedisCacheStore.html)).

The maintained `redis` gem is the public Ruby Redis API ([redis-rb repository](https://github.com/redis/redis-rb)). RubyGems lists 6.1.1 as the current release in the 6.1 line, with Ruby 3.2 or newer required and an MIT license ([redis 6.1.1](https://rubygems.org/gems/redis/versions/6.1.1)).

Decision: declare `redis ~> 6.1.1` for Rails cache integration. Cache entries must never be the source of truth for authorization, audit evidence, orders, payments, inventory, or other durable business state. A cache outage may reduce performance but must not relax a security boundary or change authoritative data.

### Sidekiq and low-level Redis access

Sidekiq depends directly on `redis-client`; the high-level `redis` gem also uses the current Redis client stack. `redis-client` is a low-level RESP3 client, and its maintainers require either per-thread ownership or a pool. They also warn that automatic reconnect can cause non-idempotent commands to be issued more than once when the connection fails at an ambiguous point ([redis-client repository](https://github.com/redis-rb/redis-client)). RubyGems lists `redis-client` 0.31.0 as the current MIT-licensed release ([redis-client 0.31.0](https://rubygems.org/gems/redis-client/versions/0.31.0)).

Decision: do not declare `redis-client` or `connection_pool` directly. Sidekiq owns and configures its internal pools, and Active Support already brings `connection_pool`; redundant direct declarations would broaden the repository's maintenance surface without creating a separate application contract. Application code should use `Rails.cache`, the `redis` API where an approved non-cache Redis need exists, or Sidekiq's documented configuration—not a new unmanaged global `RedisClient` instance.

The optional `hiredis-client` gem supplies a native protocol driver and therefore adds compilation, platform, and native-memory considerations. RubyGems lists 0.30.1 as the current MIT-licensed release ([hiredis-client 0.30.1](https://rubygems.org/gems/hiredis-client/versions/0.30.1)). Defer it until representative production-like benchmarks show Ruby protocol parsing to be a material bottleneck and deployment images prove the native extension on every supported platform.

### Redis service boundaries

Cache and job queues have different durability, eviction, failure, and access requirements. Use distinct service identities and URLs such as `REDIS_CACHE_URL` and `REDIS_SIDEKIQ_URL`, backed by distinct Redis services or independently controlled instances. Selecting different logical database numbers on one instance is not an adequate isolation boundary.

- Cache Redis may use eviction and must fail as a cache miss/drop with telemetry.
- Sidekiq Redis must not evict queued jobs and must satisfy Sidekiq's persistence requirements.
- Enqueue and worker connection failures must be visible; there must be no silent in-process or memory fallback.
- TLS, authentication, least-privilege network reachability, secret injection, monitoring, backup policy where applicable, and service capacity remain deployment responsibilities. They are not authorized by adding gems or development configuration.

## Background jobs: Sidekiq 8.1

The resolved Sidekiq 8.1.8 release requires Ruby 3.2 or newer and depends on `connection_pool >= 3.0.0`, `json >= 2.16.0`, `logger >= 1.7`, `rack >= 3.2.0`, and `redis-client >= 0.29.0`. It is licensed under LGPL-3.0 ([Sidekiq 8.1.8 dependencies](https://rubygems.org/gems/sidekiq/versions/8.1.8/dependencies)). These requirements are compatible with the repository's Ruby 3.4.13 and Rails 8.1 baseline. The official compatibility statement requires Redis 7.0+, Valkey 7.2+, or Dragonfly 1.27+ and states that Sidekiq 8 supports Rails and Active Job 7 or newer ([Sidekiq repository](https://github.com/sidekiq/sidekiq)). The 8.1 line includes forward compatibility for Active Job 8.1 ([Sidekiq changelog](https://github.com/sidekiq/sidekiq/blob/main/Changes.md)).

Decision: declare `sidekiq ~> 8.1.7` and use Sidekiq's maintained Active Job adapter. Sidekiq's official integration sets `config.active_job.queue_adapter = :sidekiq`; its adapter is shipped and maintained by Sidekiq, including compatibility handling for Rails versions whose bundled adapter is older ([Active Job integration](https://github.com/sidekiq/sidekiq/wiki/Active-Job), [adapter source](https://github.com/sidekiq/sidekiq/blob/main/lib/active_job/queue_adapters/sidekiq_adapter.rb)). Use native Sidekiq workers only when a demonstrated Sidekiq-specific capability cannot be expressed safely through Active Job.

Operational rules:

- Job arguments must be simple JSON-compatible primitives and durable identifiers, not Active Record objects or symbols. Jobs must remain idempotent and transactionally safe because delivery is at least once ([Sidekiq best practices](https://github.com/sidekiq/sidekiq/wiki/Best-Practices)).
- Configure both Sidekiq server and client connections. Sidekiq 7+ owns its Redis pools; do not pass a separately constructed `ConnectionPool` ([Using Redis](https://github.com/sidekiq/sidekiq/wiki/Using-Redis)).
- Retries are for unexpected, temporary failures. Sidekiq's default retry lifecycle is 25 retries followed by the Dead set; expected business rejections must be handled explicitly, and backtrace retention must be bounded because it consumes Redis memory ([error handling](https://github.com/sidekiq/sidekiq/wiki/Error-Handling)).
- Tests must use explicit fake, inline, or disabled modes and must not connect accidentally to a shared service. Sidekiq 8.1.1 and newer exposes scoped testing modes ([Sidekiq testing](https://github.com/sidekiq/sidekiq/wiki/Testing)).
- Do not mount Sidekiq Web, add scheduling/cron/uniqueness extensions, or expose operational endpoints unless separately authorized and protected by trusted administrator authorization.

### Solid Queue transition boundary

The current codebase deliberately uses Solid Queue and contains its schema objects and provisioning/security controls. Selecting Sidekiq does not authorize deleting those tables, migrations, protections, or historical job evidence. A production transition requires a separately approved cutover plan that inventories queued/running jobs, prevents dual enqueue, drains or explicitly retires the old queue, deploys Sidekiq workers and Redis observability, proves rollback behavior, and only then changes the production adapter. Until that plan and infrastructure are approved, production activation is deferred.

## Internationalization: rails-i18n 8.1

The lock resolves `rails-i18n` 8.1.1 in the Rails 8.1 release line, requiring Ruby 3.2 or newer, `railties >= 8.0, < 9`, and `i18n >= 0.7, < 2`, under the MIT license ([rails-i18n 8.1.1 dependencies](https://rubygems.org/gems/rails-i18n/versions/8.1.1/dependencies)). The official repository directs Rails 8.1 users to `~> 8.1.0`, includes Vietnamese locale data, permits restricting loaded locales, and warns that locales outside its explicit completeness list may remain incomplete; Vietnamese is not listed as complete ([rails-i18n repository](https://github.com/svenfuchs/rails-i18n)).

Decision: declare `rails-i18n ~> 8.1.0`, restrict available locales to `[:en, :vi]`, retain English as the default, explicitly fall Vietnamese back to English, and keep available-locale enforcement enabled. Rails describes `enforce_available_locales` as a security measure and supports explicit locale/fallback configuration ([Rails configuration guide](https://guides.rubyonrails.org/configuring.html)). Locale selection from requests must be allowlisted and scoped with `I18n.with_locale` because locale state is thread-local ([Rails I18n guide](https://guides.rubyonrails.org/i18n.html)).

This dependency provides framework messages and common translations. It does not authorize translation of canonical product names, audit data, decision records, user-entered content, or other business evidence. Missing or ambiguous Vietnamese copy must be supplied and reviewed deliberately rather than inferred from fallback behavior.

## JSON dependency decision

JSON is a Ruby default gem ([Ruby standard gems inventory](https://stdgems.org/json/)). The repository's Rails lock already resolves the independently released `json 3.1.0`, which RubyGems identifies as Ruby-licensed and compatible with Ruby 2.7 or newer ([json 3.1.0](https://rubygems.org/gems/json/versions/3.1.0)). Sidekiq 8.1.7 additionally requires `json >= 2.16.0`, so the existing locked version satisfies it.

Decision: do not add a direct `json` Gemfile entry and do not add an alternate JSON engine. A direct entry would duplicate dependencies already owned by Ruby, Active Support, and Sidekiq without defining an application-level abstraction. Continue to lock and audit the resolved version. JSON parser or generator options must never be selected directly from untrusted input; the official implementation warns that configuration options can create security risk when user-controlled ([ruby/json repository](https://github.com/ruby/json)).

The advisory review identified two 2026 JSON advisories. CVE-2026-33210 is patched from 2.19.2, and CVE-2026-54696 is patched from 2.19.9; the repository's locked 3.1.0 is beyond both fixed-version thresholds ([CVE-2026-33210](https://github.com/rubysec/ruby-advisory-db/blob/master/gems/json/CVE-2026-33210.yml), [CVE-2026-54696](https://github.com/rubysec/ruby-advisory-db/blob/master/gems/json/CVE-2026-54696.yml)). The Ruby 3.4.13 default JSON 2.9.1 would fall within CVE-2026-54696's affected range if used outside the bundle, which reinforces the requirement to execute the application through its locked bundle.

## Maintenance, licensing, and security review

| Dependency | Evaluated release/activity | License | Security and maintenance conclusion |
|---|---|---|---|
| `kaminari-activerecord` | 1.3.3, released 2026-11-05 | MIT | Current release supports the repository runtime; keep only the required components |
| `redis` | 6.1.1 release line, current at research date | MIT | High-level Rails cache API; isolate cache from durable Redis workloads |
| `redis-client` | 0.31.0, released 2026-10-05 | MIT | Transitive low-level protocol client; reconnect ambiguity reinforces idempotency requirements |
| `hiredis-client` | 0.30.x current line | MIT | Deferred native extension; benchmark and platform proof required |
| `sidekiq` | 8.1.8 resolved at lock time | LGPL-3.0 | Compatible runtime line; operational deployment and LGPL distribution obligations require normal release review |
| `rails-i18n` | 8.1.1 resolved at lock time | MIT | Correct Rails 8.1 line; locale completeness still requires project-owned review |
| `json` | 3.1.0 locked, released 2026-10-13 | Ruby | Keep transitive/default ownership and audit the resolved lock version |

Release activity and metadata above come from the linked official repositories and RubyGems pages. No source review can prove the future absence of vulnerabilities. The Ruby Advisory Database is the primary community advisory dataset consumed by Bundler Audit ([ruby-advisory-db](https://github.com/rubysec/ruby-advisory-db), [database usage](https://github.com/rubysec/ruby-advisory-db/blob/master/README.md)). On 2026-12-03, `bin/bundler-audit check --update` checked the **existing** lockfile against ruby-advisory-db commit `f77eb446ec31d7d1d1a56a1b06f76372d56f628f` (1,414 advisories, database last updated 2026-12-01) and reported `No vulnerabilities found` with exit status 0. This does not cover the proposed gems until Bundler resolves them. After dependency resolution, the exact new lockfile must pass the same updated check; any advisory affecting a resolved version blocks adoption until assessed and remediated. Container, operating-system, Redis-service, and native-extension advisories require their own scanners and are outside Gemfile proof.

## Required implementation and verification boundaries

An authorized source-code integration should:

1. Add only the four direct gems selected above: `kaminari-activerecord`, `redis`, `sidekiq`, and `rails-i18n`.
2. Resolve the lockfile without opportunistic unrelated upgrades and inspect every transitive change.
3. Keep test jobs isolated, prove pagination limits and ordering, prove locale allowlisting/fallback behavior, and prove cache failure cannot alter authoritative behavior.
4. Run the full relevant Rails suite, dependency audit, static checks, package boundaries, autoload checks, and configuration syntax checks.
5. Document the exact resolved versions after Bundler completes.
6. Treat production Redis creation, Sidekiq worker deployment, adapter cutover, Solid Queue retirement, Web UI exposure, secrets, monitoring, and network policy as separately authorized work.

## Final conclusion

The minimal compatible dependency set is `kaminari-activerecord ~> 1.3.3`, `redis ~> 6.1.1`, `sidekiq ~> 8.1.7`, and `rails-i18n ~> 8.1.0`. `kaminari-core`, `redis-client`, `connection_pool`, and JSON should remain transitive; `hiredis-client` should remain deferred. These choices fit Ruby 3.4.13 and Rails 8.1.4.1 based on the cited maintainers' compatibility statements and dependency metadata. They authorize neither production activation nor a destructive Solid Queue migration.
