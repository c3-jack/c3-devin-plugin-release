# JS and Python implementations, hooks, utilities

## C3 JS Implementation Patterns
- In a C3 JS implementation file `this` is the Type for static functions. Call sibling methods declared on the .c3typ with `this.methodName()`.
  BROKEN: fetchFromSource(since); // bare call
  FIXED:  this.fetchFromSource(since);
- Every function goes through the c3 type: no file-private helpers (underscore or otherwise) and no variables or constants outside a function. Put shared logic in a method declared on the type or on a helper type.
  BROKEN:
  var BASE = 'x';
  function doStuff() { return BASE; }
  FIXED:
  function doStuff() { var base = 'x'; return base; }
- JSON returned from C3 functions (e.g. an HttpRequest response body) is immutable JsonType. Convert before mutating:
  var data = Js.toNativeObject(resp.body);
  var isArr = data instanceof Array;
  Native arrays (`[]`) support push/concat/pop/map; C3 arrays (C3.Array.ofInt()) are immutable (use with(), withAll(), replace()). Array.isArray() may not work on C3 JsonType.
- C3 json fields on entities (e.g. a `context: json` field) return FROZEN objects; assigning a key throws 'TurboJs Object doesn't support put()'. Deep-copy first: `var ctx = JSON.parse(JSON.stringify(run.context || {}));`.

## C3 JS Implementation Rules
- Standalone functions, no class wrapper, no exports. File name equals the type name (Book.js for Book.c3typ).
- `this` is the instance for member functions and the Type for static functions.
- Use `var` (Rhino engine). Arrow functions work. `.each()` iterates C3 arrays; JSON.stringify/parse work normally; throw errors with `throw new Error('message')`.
- No `c3.` prefix in JS; types are global. Access other types by name: Book.fetch(...), Shelf.forId(id), Filter.eq(...).
- Helper types with no persistence are `type Name { ... }` (no `entity`).
- Declare signature defaults in the .c3typ, not in the implementation. New fields on existing entities should be optional or carry a default.
- Walking many records: stream and batch, not limit -1:
  function markProcessed() {
    var stream = Book.fetchObjStream({ filter: Filter.eq('status', 'Active'), include: 'id' });
    var batch = [];
    while (stream.hasNext()) {
      batch.push(Book.make({ id: stream.next().id, processedDate: DateTime.now() }));
      if (batch.length >= 2000) {
        Book.mergeBatch(batch, { mergeInclude: 'processedDate' });
        batch = [];
      }
    }
    if (batch.length > 0) {
      Book.mergeBatch(batch, { mergeInclude: 'processedDate' });
    }
  }
- Partial update:
  function updateStatus(id, newStatus) {
    return Book.make({ id: id, status: newStatus }).merge({ mergeInclude: 'status' });
  }

## C3 Execution Tags
- js: JavaScript, client or server; py: Python, client or server; js-server and py-server: server only (DB writes, secrets, security, server-only APIs); py-agents: server-only Agent runtime for AI agents, heavy ML and large libraries (heavier, slower to start).
- Default to js-server for backend JavaScript. Never put secrets in js or py (client-accessible).
- A js function calling a js-server function via this.methodName() returns NULL across the client-server boundary. Make orchestrator functions js-server too.
- Lifecycle hooks must be js-server; before* hooks return ObjList, after* hooks return an array of ObjError (see Lifecycle Hooks).
- If both java and scripted implementations exist, java wins unless @Ann.Call#stayInEngine.
- Files: MyType.js for js/js-server, MyType.py for py/py-server/py-agents; one file per type with all methods; the function name matches the .c3typ declaration; member functions use `this`.

## C3 Lifecycle Hooks
- Hooks: beforeCreate, afterCreate, beforeUpdate, afterUpdate, beforeRemove, afterRemove. Declared in the .c3typ, implemented in the .js.
- Contract: declare `~ js-server` (not `js`), receive a BATCH (array) of objects. before* hooks return an ObjList; after* hooks return an array of ObjError (`[]` when none):
  // Book.c3typ
  beforeCreate: ~ js-server
  // Book.js
  function beforeCreate(objs) {
    var errors = [];
    objs.each(function(obj) {
      if (!obj.title) { errors.push(ObjError.make({ message: 'title is missing', targetId: obj.id })); }
    });
    return ObjList.make({ objs: objs, errors: errors });
  }
  There is no ValidationErrors type. A bare array or single object from a before* hook gives: 'Invalid value <Type> for !ObjList<mixing Type>'.
- Order: beforeCreate, persist, afterCreate (same for update/remove). after* runs after a successful persist.
- before* throws: whole operation aborted. before* returns partial errors: failed objects skipped, the rest proceed. after* throws: logged, does not affect the already persisted data.
- Put validation in before* hooks and side effects in after* hooks. Do not use hooks to apply defaults; defaults belong in the .c3typ.

## C3 Python Implementation Rules
- Impl file TypeName.py for TypeName.c3typ. Functions take `cls` first: `def methodName(cls, param1, param2):` (member functions take `self`).
- The `c3` prefix is required in Python: c3.Book.fetch({'include': 'this', 'limit': 100}).objs, c3.Filter.eq('status', 'Available'), c3.DateTime.now(), c3.Book({...}) to construct.
- Return dicts/lists; they serialize to JSON. Spec params are readable as spec.field or spec['field']. pandas/numpy are fine.
- Build filters with the Filter API, never by interpolating values into a filter string:
  BROKEN: c3.Book.fetchCount({'filter': f'status == "{status}"'})
  FIXED: c3.Book.fetchCount({'filter': c3.Filter.eq('status', status)})
- Param defaults live in the .c3typ (`origin: string = "Upload"`), not in `def` (see Type Annotations). No module-level constants or file-private helpers.

## C3 py-agents Tag
- `py-agents` runs a function in a separate Python process via the Agents runtime (not JVM-embedded). Use it for streaming (`stream<string>` return, which also keeps the SSE connection alive past the gateway timeout), long agent loops (over 5 minutes) and real-time chat.

## C3 Utility Functions
- Logging: create the logger inside the function; no module variable. Never console.log or print.
  function process(id) {
    var logger = C3.logger('Book');
    logger.info('processing {}', id);
    logger.warn('unexpected status for {}', id);
    logger.error('failed {}', id);
  }
- Js.toNativeObject(c3Obj) converts a C3 array/object to a native JS one (for .map/.filter/.indexOf). `Set` is available for dedup (`[...new Set(values)]`).
- Str.randomUuid() for unique ids; use JS string methods for case ('x'.toUpperCase()), there is no Str.toUpperCase.
- Helper types: a non-entity `type LibraryHelper { normalize: function(input: string): string js-server }` holds static utility functions; put reusable logic there instead of file-private helpers.
- Dynamic type: Type.fromString('Book').fetch({ include: 'this', limit: 10 }).objs, or C3.type('Book').fetchCount(...). `this.meta().name` is the current type name in a generic method.
- Deterministic ids: SHA256.hashString(category + '-' + value) gives the same id for the same content, so a merge is idempotent (platform type, .vs-cache/platform/src/typesys/util/SHA256.c3typ).
- JSON in JS: JSON.stringify/JSON.parse; a method declared to return json can return a plain object.
