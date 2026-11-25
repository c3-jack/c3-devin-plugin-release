# Entity types, fields, calcs, annotations

## C3 Entity Type Syntax
- Declaration: `entity type Name mixes MixinName type key "KEY" { ... }`. id, name, meta, version are automatic; never declare them. No semicolons or commas between fields.
- Required `!`; default `= value`; calc `calc expr`; collections in brackets; `const` for constants; reverse collections `[Child](parentField)`.
- Functions: `methodName: function(param: Type): ReturnType js-server` (or `py-server`). Omit the return type when nothing is returned; `void` is not a valid return type.
- Example:
  entity type Book mixes Auditable type key 'Book' {
    title: !string
    isbn: !string
    copies: int = 1
    status: BookStatus
    shelf: Shelf
    loans: [Loan](book)
    fullTitle: string calc title + ' (' + isbn + ')'
    childTypeArray: const [string] = ['Loan']
    userFetch: function(spec: FetchSpec): FetchResult js-server
    renew: member function(days: int): json js-server
  }
- Static vs member: a static function is called on the type (`Book.userFetch(spec)`, `this` is the type); a member function is called on an instance (`book.renew(7)`, `this` is the instance and `this.get('this')` loads it).
- Inheritance: `entity type Team extends OrgUnit type key 'Team' { ... }`; the base must be declared `extendable`.
- Nested spec type: `type Book.SearchSpec { shelfId: !string  titleLike: string }`; use as `search: function(spec: Book.SearchSpec): [Book] js-server`.
- Unique constraint: `@db(unique=['isbn'])` before the entity declaration. A duplicate create/merge throws a database constraint error.
- stored calc vs calc: see Calc Fields.

## C3 Enum Type Syntax
- No commas between values:
  enum type LoanStatus {
    Open = 'Open'
    Renewed = 'Renewed'
    PastDue = 'Past Due'
    Returned = 'Returned'
  }
  entity type Loan { status: LoanStatus }
- JS `LoanStatus.Open`, Python `c3.LoanStatus.Open`.
- Filters take the display string (right side of `=`): `Filter.eq('status', 'Past Due')`. Not `LoanStatus.PastDue`, not the key.

## C3 Field Types Complete
- Primitives: int (64-bit), double, float (32-bit), decimal (arbitrary precision), boolean, string, datetime, binary, json, native.
- Collections: `[int]` or `array<int>`, `set<string>`, `map<string, json>`, `stream<Event>` (read-once).
- Special: any, anyof<T1, T2>, mixing (dynamic reference to most specific subtype), function(args): returnType, lambda(args): returnType, and any type name as a reference.

## C3 Calc Fields
- `stored calc` is persisted; `calc` is computed on read:
  fieldName: type stored calc expression
  fieldName: type calc expression
- Use stored for fields needed in filters/sorting or that are expensive; non-stored for cheap, always-fresh values. Stored calcs go stale when dependencies change without a re-save.
- Collection syntax uses `.(condition)`:
  count(loans.(returned == false))
  loans[0].(returnedOn == null).dueDate
- Conditional: `exists(value) ? value : defaultValue`
- Gotchas:
  - Avoid stored calc on KV-store types (CalcFieldsQueue congestion).
  - collection[0] needs an @db(order=...) annotation on the collection.
  - Custom logic needs an ExpressionEngineFunction; arbitrary JS is not allowed in calc expressions.
- Examples:
  fullName: string calc firstName + " " + lastName
  displayName: string calc exists(branch) && exists(branch.name) ? branch.name : ""
  loanCount: int calc count(loans)
  openLoanCount: int calc count(loans.(returned == false))
  totalCopies: int calc sum(books.copies)
- Case-insensitive sort/search needs no stored calc: use `order: 'descending(lowerCase(title))'` and Filter.containsIgnoreCase.
- Synchronous per-request refresh of stored calcs (no CronJob/BatchJob): FetchSpec has refreshCalcFields: boolean and calcFieldsToRefresh: [string]. Passing them on fetch()/get() recomputes AND persists the named stored calc fields for matched records in-request:
  Book.fetch({ filter: Filter.eq('id', someId), refreshCalcFields: true, calcFieldsToRefresh: ['calcFieldA', 'calcFieldB'] })
  Use after a direct mergeBatch backfill leaves dependent stored calcs stale. Trace the full dependency chain and refresh upstream types first: if TypeB.summary stored-calcs over TypeA's stored calc, refresh TypeA, then TypeB.

## C3 Spec Types
- Spec types are transient `type` declarations (no id/name/meta/version) used as parameter containers; fields are usually required (`!`). Nest under a parent with `type Book.FilterSpec { ... }`.
  type BookQuerySpec { shelfId: !string  genre: string }
  entity type Book { queryBooks: function(spec: BookQuerySpec): json js-server }
  function queryBooks(spec) {
    var filter = Filter.eq('shelf.id', spec.shelfId);
    if (spec.genre) { filter = filter.and().eq('genre', spec.genre); }
    return Book.fetch({ filter: filter, include: 'this', limit: 100 }).objs;
  }

## C3 Reserved Keywords
- Never declare id, name, meta, version, make or type as field names: they are auto-generated or reserved (meta holds system timestamps; version is optimistic concurrency; make is the constructor; type returns the type object).

## C3 Type Annotations
- Method declarations: `name: function(param: Type): ReturnType js-server`. Tags: js-server and py-server run server-side; optional params `param: ?string`; `json` return for unstructured data (multiple return types are unsupported; use json). `void` is not a valid return type; omit the return type.
- Param defaults go in the .c3typ, not the impl: the platform marshals from the signature, and a default written only in the Python/JS impl never fires (it is null/None if no .c3typ default).
  BROKEN: c3typ `uploadFile: function(id: string, origin: string): Attachment py` + py `def uploadFile(cls, id, origin="Upload")`
  FIXED: c3typ `uploadFile: function(id: string, origin: string = "Upload"): Attachment py` + py `def uploadFile(cls, id, origin)`. Keep defaulted params trailing by convention.
- Annotations: @db (Type/Field: index, unique, length, order, datastore), @ser(name=...) (map CSV/reserved/special-character names), @ts (timeseries treatment), @config (override levels, secret), @constraint (required, length), @deprecated, @beta, @dependency (fields loaded before a hook/method), @vector(dimension=N) (pgvector).
  @db(index=['shelf', 'status'], order='descending(meta.created)')
  @db(unique=['isbn'])
  @db(index+=['genre, status'])  // add an index on a 1M+ row type
  @ser(name='Order Date') orderDate: datetime
  @vector(dimension=768) emb: string

## C3 Private Methods
- `private` on a method declaration hides it from docs and from callers outside the package:
  internalHelper: private function(data: json): json py
- Do not create underscore-prefixed or file-private helper functions: C3 only loads impl files matching a .c3typ name and only exposes functions declared on the type.
