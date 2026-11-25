# Type kinds, mixins, polymorphism, remix, config

## C3 Type System
- Kinds: `entity type` (persisted, CRUD, auto id/name/meta/version), `type` (transient: specs, helpers; no auto-fields; the keyword for value types is `type`, NOT `value type`), `enum type`, `mixin type` (added via `mixes`). One type per .c3typ; the .js/.py has the same base name; a type may have both.
  entity type Book mixes Auditable type key 'Book' { ... }
  type LibraryHelper { normalize: function(input: string): string js-server }
  enum type StatusEnum { Available = 'Available'  Loaned = 'Loaned' }
  mixin type Auditable { createdBy: string  updatedBy: string }
- A type that will have subtypes must be `extendable entity type`; otherwise `extends` fails. See Extendable Type Polymorphism for overriding methods.
- Platform vs project type: find it in .vs-cache/ (`find .vs-cache -name 'TypeName.c3typ'`) and cite the path; if absent, check the workspace packages. A few runtime built-ins (Js, Str) have no .c3typ but are usable. Not every mixin is platform (Cached, AccessControlEntity, StringSerializable are; cascade mixins are project-specific).
- this.type().name() returns a type name; typeName() does not exist on the type proxy.
- `Workflow` is a built-in platform type: do not name your own type Workflow (it collides silently); namespace it (LoanWorkflow).
- C3 casts a member function's return to its declared type: returning a plain object with extra fields from a function declared to return a value type throws 'Missing fieldType'. Declare `json` when you need extra metadata.
- C3 json parameters: the RPC json parser can NPE on the reserved words 'function' and 'type' appearing in a json value (e.g. OpenAI tool format). Pass such payloads as a JSON string and JSON.parse on the server.
- Fetching a polymorphic base with include: 'this' does not return subtype-only fields; fetch as the subtype (which returns all rows in the shared table, so distinguish by non-null subtype fields).

## C3 Mixin Pattern
- `mixin type Name { ... }` adds fields and methods to entity types via `mixes`; multiple are allowed: `entity type Book mixes Auditable, Taggable { ... }`.
  mixin type Auditable {
    createdBy: string
    updatedBy: string
  }
  entity type Book mixes Auditable type key 'Book' {
    title: string
  }
- Not every mixin is a platform built-in. Verify with `grep -r 'MixinName' .vs-cache/platform/src/`; if it is not there it comes from another package. Platform examples: Cached, AccessControlEntity (security), StringSerializable.
- BaseLogic adds logic/rule evaluation to a type.
- Nested children created in one call: `Shelf.make({ id: 'S1', books: [Book.make({ id: 'B1' })] }).merge()` creates the shelf and its books when the type supports cascade.

## C3 Mixin Types Complete
- Persistable: DB storage, CRUD, system fields. Identified: id + forId. Named: name + forName. Taggable: tags + withTag/withoutTag/hasTag. Versionable: version + versionEdits + versionHistory(). WithKey: keyField(). SeedData: seed lifecycle. Metadata: read-only system metadata. FeatureEvaluatable: evalMetric/evalMetrics/listMetrics. Canonical: standardized schema with validation. External: external data mapping. Timeseries: normalization/aggregation. Parametric: generic types (Pair<A,B>). AclEnabled: per-object ACL.
- Combine: `entity type Book mixes Identified, Named, Taggable { ... }`.

## C3 Extendable Type Polymorphism
- Subtypes of an `extendable entity type` override inherited member functions with `~ js` (or `~ js-server`) in the subtype .c3typ. The tilde makes C3 dispatch to the subtype's .js on the actual instance type. No signature redeclaration is needed; it is inherited from the parent. Think of .c3typ as a C header file.
- BROKEN: hand-rolled dispatch in the base .js, branching on type name or on which fields are present.
  function execute(context) {
    var typeName = resolveType(this.id);
    if (typeName === 'RouterItem') return executeRouter(context);
  }
  FIXED:
  // BookItem.c3typ
  entity type BookItem extends LibraryItem {
    isbn: !string
    describe: ~ js-server
  }
  // BookItem.js: this IS the BookItem instance
  function describe() {
    var item = this.get('this');
    return item.isbn;
  }
- Copying an instance to a new id as the correct subtype, without per-subtype field copying:
  var values = oldItem.fieldValuesByFieldName();
  values.id = newId;
  delete values.meta;
  oldItem.type().make(values).create();

## C3 Remix Pattern
- `remix type VendorType { customField: string  customMethod: function(input: string): string js-server }` adds fields, methods and annotations to an existing type in place, from a different package. It cannot change name, base type or mixins, cannot override existing fields/methods/implementations, and cannot remix `final` types.
- Remix augments the same type under the same name; `extends` creates a new child type (and is the only way to override methods).

## C3 Config Pattern
- C3 has no `ConfigCache` type. Config is the Config mixin plus Singleton:
  @config(maxOverride='APP', minOverride='APP')
  type LibraryConfig mixes Config, Singleton {
    baseUrl:    string = "https://example.com"
    apiKey:     string
    maxRetries: int = 3
  }
- Defaults go in the .c3typ (`field: type = value`). Never put secrets in JSON or seed files.
- Secrets are write-only: they can be set but not read back. Do not pass secret values on `c3 exec` command lines or embed them in source; they end up in shell history and logs. Set them through the environment's secret-management path.

## C3 Changelog Pattern
- The platform ChangeLog system tracks data changes via invalidation queues (source: .vs-cache/platform/src/async/: ChangeLogListener, ChangeLogQueue, ChangeLogQueueEntry, ChangeLogContext). ChangeLogListener is a `type` mixing Value with three abstract methods:
  - shouldLog(typeRef, changes, sourceOperInfo): boolean
  - logInfo(typeRef, changes, sourceOperInfo): map<string, IT>
  - process(typeRef, logs): void
  It is the platform's mechanism for reacting to data changes, not a user-facing audit trail.
- A user-facing audit trail is a project-level pattern you build with an entity:
  // BookChangelogEntry.c3typ
  entity type BookChangelogEntry {
    parent: !Book
    title: !string
    description: string
    timestamp: datetime
    user: string
  }
  // Book.c3typ
  entity type Book {
    changelogEntries: [BookChangelogEntry](parent)
  }
  // Book.js
  function logAction(bookId, action) {
    BookChangelogEntry.make({
      parent: { id: bookId },
      title: 'Action Performed',
      description: 'Details: ' + action,
      user: User.myUser().id,
      timestamp: DateTime.now(),
    }).create();
  }
