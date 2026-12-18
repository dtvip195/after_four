# Branch-context mixed-version rollout

**Document status:** ACTIVE

This is local H1 remediation evidence, not production authorization.

## Purpose

Branch selection is shared mutable session state. Current clients use compare-and-set (CAS) with `branch_context_version`; older workforce clients call the legacy selection function, and older Owner clients update `selected_branch_id` without a version predicate. During a rolling deployment, every writer must advance one database-owned clock so a current client cannot commit against stale state.

Migration `20261217137400_enforce_branch_context_mixed_version_clock.rb` is the expand step. It installs `BEFORE UPDATE` triggers on workforce and Owner session rows. A context change that keeps the old version is treated as a legacy write and receives exactly one increment. A current write may supply exactly `old + 1`. Larger jumps fail closed.

## Reader and writer inventory

| Authority | Active reader | Active current writer | Mixed-version writer protected by the expand migration |
| --- | --- | --- | --- |
| Workforce | `Identity::Infrastructure::Adapters::BrandSessionStore#branch_context` and authenticated authorization context | `identity_compare_and_select_workforce_branch(..., integer)` through `WorkforceBranchSessionsController#update` | `identity_select_workforce_branch(uuid, varchar, uuid)` |
| Owner | `ActiveRecordOwnerSessionBranchContext#state` and trusted Owner context | `ActiveRecordOwnerSessionBranchContext#compare_and_select` under a row lock | Prior Owner application code updating `owner_authentication_sessions.selected_branch_id` directly |

Downstream POS, catalog, order, preparation, customer, loyalty, inventory and printing endpoints read the trusted selected Branch from the authenticated context. They do not write Branch context. Historical migrations and authentication-session creation may initialize fields but are not runtime selection writers.

The web client sends `If-Match: "v<version>"` for both authority types. `PosBranchScopeProvider` serializes local selection attempts with an operation epoch. On a stale response it reloads the server snapshot before exposing another usable context; in-flight POS operations retain their captured Branch generation and reject a response from an obsolete selection.

## Privilege contract

Both workforce selection functions are `SECURITY DEFINER`, have fixed safe search paths, deny `PUBLIC`, and grant `EXECUTE` only to the configured runtime role while both protocols coexist. The trigger functions are `SECURITY DEFINER` with `search_path = pg_catalog, pg_temp`; they deny `PUBLIC` and are not executable by the runtime role. PostgreSQL invokes them only through their table triggers.

Provisioning and verification recognize the trigger functions only after schema migration `20261217137400`, allowing the provisioner to operate against both the prior and expanded schema. Do not remove the legacy function or its runtime grant until deployment evidence proves that every old application instance has drained.

## Rollout and verification

1. Back up and verify recovery procedures using the normal release process.
2. Apply the expand migration before deploying current application instances.
3. Immediately verify both triggers, both selection-function ACLs, trigger-function ACLs, and the configured runtime role.
4. Deploy current instances gradually. Keep the legacy function available until all previous instances and jobs have drained.
5. Monitor stale-context conflicts and rejected version-step violations. A conflict is a reconciliation signal, not permission to retry a business command blindly.
6. Run the focused disposable migration and concurrency specs against a populated prior schema.
7. Treat later legacy-function removal as a separate contract migration with independent approval and rollback planning.

This migration is deliberately irreversible. If rollout fails after it is applied, recover forward: keep the triggers and compatible legacy function in place, correct the application or privilege configuration, verify on disposable infrastructure, and redeploy. Do not drop the version clock while old and new writers can coexist.

## Local evidence commands

Run only against disposable test infrastructure:

```bash
cd backend
B2_DATABASE_PROOF_AUTHORIZED=1 script/run_disposable_tests \
  spec/integration/branch_context_cas_expand_migration_spec.rb \
  spec/integration/platform_root_managed_device_runtime_role_spec.rb

script/run_disposable_tests \
  spec/requests/branch_context_selection_concurrency_spec.rb
```

Passing local evidence does not authorize a production migration, deployment, Platform Root activation, or operational use.
