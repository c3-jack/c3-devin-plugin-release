# HTTP, ingestion, transforms, general gotchas

## C3 HttpRequest Outbound REST Pattern
- This is the one outbound HTTP API. Build with only method and url, then chain:
  var req = HttpRequest.make({ method: 'POST', url: fullUrl });
  req = req.withHeader('Content-Type', 'application/json');
  req = req.withBodyString(JSON.stringify(payload));
  var resp = req.sendSync();
  var body = JSON.parse(resp.string());   // resp.statusCode is the int status
- BROKEN: HttpRequest.make({ method: 'GET', url: u, headers: { 'Accept': 'application/json' } }) gives 'Missing HttpRequest#fieldType[headers]'.
  FIXED: var req = HttpRequest.make({ method: 'GET', url: u }).withHeader('Accept', 'application/json');
- Use `url`, not `uri`. Http.get/Http.post, HttpClient, HttpInvoker, axios and require() are not available in C3 JS.
- Auth: calls to a C3 endpoint authenticate with the header `Authorization: c3auth=<token>` (same form the vite dev proxy sets). Third-party APIs use their own scheme (e.g. `Authorization: Bearer <token>`). Never hardcode or log tokens.
- Read config for URLs from a Config type (see Config Pattern), not literals.
- Methods that make HTTP calls must be js-server.

## C3 Common Gotchas
- fetch without `include` returns only ids; always pass include: 'this' at minimum.
  BROKEN: Book.fetch({ limit: 100 }).objs.each(function(r) { log(r.title); }) // undefined
  FIXED: Book.fetch({ limit: 100, include: 'this' })
- forId(id) returns a stub, not loaded data. Load with `Book.forId('B1').get('this')`.
- Reference fields need explicit include.
  BROKEN: Loan.fetch({ include: 'this' }).first().book.title // undefined, book is just { id }
  FIXED: Loan.fetch({ include: 'this, book.this' }).first().book.title
- JS has no `c3.` prefix; Python always uses it. DateTime.now() in JS, c3.DateTime.now() in Python.
- `||` does not work in filter strings; build with the Filter API: Filter.intersects('status', ['Draft', 'Pending']).
- Enum values in filters use the display string: 'Draft', not 'StatusEnum.Draft'.
- Never declare id, name, meta, version (auto-added) in .c3typ; never populate meta. `make` and `type` are reserved field names.
- JS function signatures must match the .c3typ declaration exactly (same param names).
- Fetched collections are C3 arrays, not JS arrays: use .each() or .toArray(). .each() on null throws; null-check results.
- Filter.exists('field') checks non-null; for strings it does NOT exclude the empty string.
- Paging: do not use limit -1 from the UI; paginate with limit/offset and fetchCount. In backend code that must walk everything, stream with fetchObjStream.
- Lifecycle hooks (beforeCreate/afterCreate...) must be declared `~ js-server`, receive a BATCH (array) of objects, and before* hooks return ObjList: `return ObjList.make({ objs: objs, errors: errors.build() });` (after* hooks return an array of ObjError, `[]` when none). Wrong return gives 'Invalid value <Type> for !ObjList<mixing Type>'.
- @dependency(include='field1, field2') on a hook ensures those fields are loaded before it fires.
- Duck types with the Persistable mixin fail on 8.10.0-rc with 'Implementation of type is invalid JavaScript for actionEngine js-client-browser'.
- Arrow serialization can hit a 2GB internal limit and OOM executors on large Python datasets.
- eval()/evaluate against KV-store backed types without a filter can loop forever; always filter.
- Logging: C3.logger created inside the function; never console.log or print.
- c3Action calls static methods, c3CreateAction create/merge, c3MemberAction instance methods.

## C3 Platform Gotchas
- DateTime.parse(str, null) throws 'Invalid value null'. Reliable ISO parse in `js`: DateTime.fromMillis(new Date(isoString).getTime()). Compare with isBefore/isAfter.
- CronJob effective minimum cadence is about 60s on hosted envs; a 15-second expression fires roughly once a minute.
- `c3 sync` on hosted envs targets the env's dev (ide) app, not the user app: `c3 sync -s https://<cluster>/<env>/dev`. Pointing at the user app fails with 'Missing TypeMeta Ide in pkg ... Sync needs an app whose root package provides Ide'.

## C3 Data Transforms
- Transforms convert raw data (CSV, JSON) into entity instances. Chain: SourceType (raw columns) to Canonical type (intermediate) to target entity, named consistently SourceTypeName, CanonicalTypeName, TargetEntityType.
  // SourceType (.c3typ)
  entity type RawBookData mixes FileSource type key 'RawBookData' {
    sourceCollection: !FileSourceCollection
    rawTitle: string
    rawIsbn: string
    rawCopies: string
  }
  // Canonical type (.c3typ)
  entity type CanonicalBook {
    title: string
    isbn: string
    copies: int
  }
  // Transform (.js)
  function transform(raw) {
    return Book.make({
      title: raw.rawTitle,
      isbn: raw.rawIsbn,
      copies: parseInt(raw.rawCopies),
    });
  }

## C3 SourceFile Ingestion
- Pipeline: FileSourceCollection (where files land) -> SourceType (raw columns, `entity type RawBook mixes FileSource type key 'RawBook'`) -> canonical type -> Transform JS -> target entity. A transform maps ONE record at a time: no joins, aggregation or dedup (use a BatchJob).
- Write a CSV into the inbox, sync metadata, process:
  var dest = FileSourceCollection.forName('BookFiles').inboxUrl() + '/Books_' + timestamp + '.csv';
  var file = C3.File.make(dest);
  file.writeObjs(ExternalBook.fetchObjStream({ filter: filter, include: 'this' }), FileObjsOperSpec({ serType: 'RawBook' }));
  var sf = SourceFile.syncFileMetadata(file.url);
  sf.process();
  To ingest an existing file: C3.File.make({ url: existingUrl }).move(dest) and then syncFileMetadata + process.
- C3.File.make keeps the C3 prefix in JS (File is one of the few exceptions).
- Done check: sf.sourceStatus().state in 'completed', 'failed', 'rejected', 'stopped'.
