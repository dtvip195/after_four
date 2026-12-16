# Full Regression and Verification

**Document status:** ACTIVE

**Environment:** Ruby 3.4.13, Rails 8.1.4.1, PostgreSQL 18.7, Node 24.22.1, Chromium,
Docker Desktop 29.8.0

## Final passing results

| Area | Command/scope | Result |
|---|---|---|
| Root/admission/LAN/concurrency | `script/run_disposable_tests` with four focused specs | 35 examples, 0 failures |
| Architecture | I1 plus Platform and Identity boundary specs | 13 examples, 0 failures |
| Populated migrations | Governance history plus Permission Profile migration specs | 3 examples, 0 failures |
| Full backend | `script/run_disposable_tests` | 1,237 examples, 0 failures; seed 1026; 83.50% line / 53.40% branch coverage |
| Root real browser | guarded Platform Administration spec, fresh database, retries 0 | 1 passed; scenario 42.6s |
| Full browser | `script/run_pos_frontend_e2e --project=desktop-chromium --retries=0` inside disposable runner | 75 passed in 4.0m; Root scenario 52.4s |
| Focused mocked browser | four Platform/Owner spec files, retries 0 | 7 passed in 9.3s |
| Frontend typecheck | `npm run typecheck` | Passed |
| Frontend lint | `npm run lint` | Passed |
| Frontend production build | `npm run build` | Passed; 2,413 modules transformed |
| Frontend audit | `npm audit --json` | 0 vulnerabilities |
| Mobile typecheck/lint | `npm run typecheck`; `npm run lint` | Passed |
| Mobile tests | `npm test -- --watchman=false` | 22 suites, 87 tests, 0 failures |
| Mobile Android production export | `npx expo export --platform android` | Passed; 1,432 modules; 3.4 MB Hermes bundle |
| Mobile bundle reachability | diagnostic source-map export and 1,439-source inspection | No `glob`, `minimatch`, Jest, coverage, or `@expo/fingerprint` source included |
| Mobile full audit | `npm audit --json` | Exit 1: 22 moderate, 0 high/critical; documented residual |
| Mobile production-installed audit | `npm audit --omit=dev --json` | Exit 1: 20 moderate, 0 high/critical; bundle exclusion proved separately |
| RuboCop | `bundle exec rubocop` | 1,509 files, no offenses |
| Brakeman | `bundle exec brakeman --no-pager` | 80 checks, 0 warnings/errors |
| Ruby audit | `bundle exec bundle-audit check --update` | 1,465 advisories; no vulnerabilities; DB commit `d11a222...` |
| Packwerk | `bundle exec packwerk check` in disposable runner | 1,493 files; no offenses or stale violations |
| Packwerk validation | `bundle exec packwerk validate` in disposable runner | Successful |
| Zeitwerk | `bundle exec rails zeitwerk:check` in disposable runner | “All is good!” |
| Documentation | `ruby script/verify_documentation.rb` | 389 Markdown documents, 52 canonical declarations; passed |
| Deployment | `script/verify_deployment_topology` with unique project/ports | Passed; cleanup verified empty |
| Diff hygiene | `git diff --check` | Final result recorded after report generation below |

The complete Rails run covers empty-database full migration replay, checked-in `structure.sql` load,
message-catalogue currency, authorization/tenant boundaries, concurrency, audit immutability, and all
ordinary backend regression specs. Stateful tests used disposable databases; the full browser run used
one fresh invocation-owned database and a loopback Rails server.

## Observed failures and corrections

No failure was omitted:

1. The initial focused TOTP recovery request test expected a five-minute expiry, while the actual
   recovery ceremony is 15 minutes. The test now travels past the returned `expires_at`; 35/35 pass.
2. The first expanded Root browser run reached recovery but used an ambiguous `role=alert` locator.
   It was narrowed to the translated failure alert; the focused run and full suite pass.
3. The first full Rails run reported 1,237 examples / 2 failures because the new migration spec reused
   generic constants from an existing migration spec. Migration-specific constant names removed the
   load-order collision; both migration specs passed together, then 1,237/1,237 passed.
4. Documentation validation initially rejected descriptive compound status labels and then detected
   ADR-0021's non-exact accepted status. Status fields were normalized and amendment/history state
   separated; validation passes.
5. The first mobile audit was blocked by sandbox DNS. The network-authorized rerun produced the exact
   22/20 moderate counts recorded above.
6. The first mocked browser command could not bind loopback port 5174 in the sandbox. The approved
   host-permitted rerun passed 7/7.
7. The first topology attempt lacked the Docker CLI path, and the next found Docker Desktop stopped.
   After Docker was launched with approval, the same scoped proof passed and cleanup was verified.
8. RuboCop could not write its optional user cache under sandbox policy, continued without cache, and
   completed with no offenses. The first Ruby audit update similarly lacked permission to update its
   external advisory checkout; the approved rerun passed.

## Skips and limitations

- The full Rails suite reports its repository-standard `b2_database` exclusion configuration; no spec
  in this repository is currently tagged `b2_database`, and all 1,237 discovered examples ran.
- No physical Windows host, router, certificate store, same-LAN client, or off-LAN/VPN client was
  available. Physical LAN enforcement is NOT VERIFIED.
- No forced mobile dependency fix was run because npm's proposed versions are incompatible major
  changes and the affected packages were absent from the exported runtime bundle.

## Final diff hygiene

`git diff --check` completed with exit code 0 and no output after all source, documentation, and report
files were generated.
