# userFetch scoping, ACL, roles, testing

## C3 userFetch Pattern
- A backend security layer: userFetch scopes results to the caller's org no matter what filter the frontend sends. Declare `userFetch: function(spec: FetchSpec): FetchResult js-server` and `userFC: function(spec: FetchSpec): int js-server`.
- Wrap the client filter in parentheses so it cannot change precedence against the org filter, and parse it with the Filter API rather than interpolating it:
  function userFetch(spec) {
    var orgFilter = orgFilterForCaller() /* your app's helper, e.g. Filter.eq('org.id', <caller's org id from User.myUser()>); the platform has no UserGroup.getFilterForUserGroup */;
    var finalFilter = spec && spec.filter ? orgFilter.and().paren(Filter.lit(spec.filter)) : orgFilter;
    return this.fetch(spec.withField('filter', finalFilter));
  }
  function userFC(spec) {
    var orgFilter = orgFilterForCaller();
    var finalFilter = spec && spec.filter ? orgFilter.and().paren(Filter.lit(spec.filter)) : orgFilter;
    return this.fetchCount(spec.withField('filter', finalFilter));
  }
- Defaults for include/limit belong in the FetchSpec type, not in code. Cap the page size on the backend; do not let the client pass limit -1.
- The frontend's spec.filter is still untrusted text: never build it from raw user input; send structured params to a purpose-built method when the filter must include user values.

## C3 ACL Pattern
- ARCHITECTURE: Entity mixes AclEnabled (adds acl: [AclEntry] field). Requires two seed files:
  1. AclPrivilege seed — defines who gets access
  2. EnableAclPrivilege seed — turns on enforcement (enabled: true)
- CHECK ACCESS:
  obj.myUserCanRead(true)    // returns boolean
  obj.myUserCanUpdate(true)  // returns boolean
- GRANT ACCESS:
  obj.grantMemberReadUpdateRemove(member).merge()  // MUST persist after granting
- MIXIN ORDER MATTERS: Configurable → AclEnabled → Versionable (in this order)
- GOTCHAS:
  - ACL not enforced until EnableAclPrivilege exists with enabled: true
  - Must include 'acl' in get() or pass getIfAclIsMissing: true
  - Must persist (merge) after mergeAclEntry or grantMemberReadUpdateRemove

## C3 Role Naming Convention
- Roles are `{Package}.Role.{RoleName}` (e.g. Library.Role.Librarian), defined in metadata/Role/<Package>.Role.<Name>.json with id, permissions[] and dataPermissions[]. Add: `User.make('email').addToGroup('Library.Role.Librarian')`; remove with removeFromGroup. (Prefer User.addToGroup over merging UserGroup.users.)
- dataPermissions only apply at the role that declares them; nested roles do not inherit or propagate them, so scope each role explicitly.
- A new backend method needs a Role permission grant in the same change.
- Tables written by a job (derived or cached tables): user-facing roles get read only (`allow:<Type>:read:`) plus the one method that triggers the job. Never grant them merge/mergeBatch/remove/removeBatch on those tables or AsyncAction/BatchJob methods.
- Test impersonation: C3.app().setMode('test'); TestIdp.createUser(username, first, last, email); TestIdp.setPassword(user, pw); TestIdp.addUserToGroup(user, roleName).

## C3 Testing Patterns
- JS: Jasmine in test/js-rhino/test_<Name>.js; Python: pytest in test/py/. Use the TestApi lifecycle for every fixture: createContext in beforeAll, createBatchEntity/createEntity, `TestApi.waitForSetup(ctx)` right after creation, `TestApi.teardown(ctx)` in afterAll. Never create/remove fixtures with raw create()/remove(); never replace TestApi with a hand-written stand-in. See the c3-testapi skill for the full template.
- Assert only on fixtures this test created (other rows may exist); use unique ids like test_<name>_<thing>.
- TestApi needs the `testtools` package (directly or via baseToolkit) in c3pkg.json dependencies, pinned to the server MAJOR.MINOR (e.g. "testtools": "8.11"). "*" or a mismatched version leaves TestApi undefined and every test fails with ReferenceError.
- Entities from TestApi fixtures may not be fully hydrated: BROKEN `this.entity.validate()`. FIXED `Book.forId(this.entity.id).get('this').validate()`.
- Run with `c3 exec` calling TestRunner; there is no `c3 test`.
