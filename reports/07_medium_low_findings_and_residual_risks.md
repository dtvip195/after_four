# Medium/Low Findings and Residual Risks

**Document status:** ACTIVE

## PM-M1 / REV-M2 — contradictory authority documents — RESOLVED

Root cause was a canonical split between direct Root assignment language, restored
`qualified-majority-v2`, and stale “governance removed” notices. Accepted ADR-0027 now owns admission;
ADR-0021 owns non-admission lifecycle governance and historical evidence. Canonical baseline, domain,
Identity authorization, API/data contracts, Platform Administration, notification catalogue, status
registers, deployment material, and historical notices were reconciled. Documentation verification
passes 389 Markdown documents and 52 canonical declarations.

## PM-M2 — incomplete architecture guards — RESOLVED

The general guard omitted Platform Application and could miss extracted files. It now recursively
scans Brand Management, Identity, and Platform Application code and forbids framework, ENV,
composition, and persistence leakage. Dedicated full-root guards prevent Platform runtime/composition
access and Identity-to-Brand-Management-Infrastructure access. Focused architecture tests, Packwerk,
validation, Zeitwerk, and full Rails all pass.

## PM-M3 — mobile transitive advisories — MITIGATED RESIDUAL

`npm audit --json` reproduces 22 moderate vulnerabilities across the complete mobile install.
`npm audit --omit=dev --json` reports 20 because Expo/Expo Router package metadata retains CLI,
fingerprint, and testing chains in the production-installed graph. Material paths are:

- `expo@58.1.3 -> @expo/fingerprint@0.22.0 -> minimatch@10.2.6`; and
- Expo Router/testing/Jest/coverage chains through `glob`, `minimatch`, `test-exclude`, and
  `babel-plugin-istanbul`.

npm's suggested remedies move to incompatible Expo 52 or Jest Expo 56 and are marked SemVer-major.
Applying `npm audit fix --force` would be a downgrade/breaking platform change and was rejected.

Production reachability was tested rather than inferred. Expo exported an Android Hermes production
bundle (1,432 modules, 3.4 MB) and a no-bytecode/source-map diagnostic export. All 1,439 source-map
entries were searched; none referenced `glob`, `minimatch`, `@expo/fingerprint`, Jest, `@jest`,
`test-exclude`, or `babel-plugin-istanbul`. Mobile typecheck/lint, 22 suites/87 tests, and export pass.

Residual risk is build/CLI/test-time processing of maliciously complex patterns, not an identified
application runtime parser. Keep lockfiles pinned, do not feed untrusted patterns to tooling, monitor
compatible Expo/Jest releases, and rerun both audits plus the bundle-manifest check during the next
authorized dependency update.

## PM-L1 / REV-L1 — diffuse workflow facade — DOCUMENTED RESIDUAL

Module extraction reduced file size but the stable Owner administration operation facade still spans
several business administration areas. Admission has been removed from that coupling and now uses a
dedicated policy/use-case flow. Remaining modules are cohesive, dependency direction passes, and no
behavior defect was found. A facade/router replacement would alter unrelated controller and use-case
contracts without a demonstrated security or transactional seam; that broad rewrite is deferred to a
separate architecture workstream. Residual impact is Low change coupling.

## PM-L2 — diff whitespace — RESOLVED

The five inherited EOF defects and remediation-introduced trailing spaces were removed. Final
`git diff --check` evidence is recorded in report 08.

## External Production residual

Physical Windows/LAN enforcement is not one of the Medium/Low findings, but remains the acceptance
condition attached to PM-C2. Repository controls pass; Production remains blocked until site evidence
proves the real firewall, listener, router, certificate, same-LAN, and off-LAN behavior.
