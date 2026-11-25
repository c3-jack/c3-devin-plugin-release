# CRUD, batch, delete, transactional create

## C3 Batch Operations
- mergeBatch() creates/updates multiple entities in one call and returns a BatchResult (not an array); read `.objs`:
  var objects = [Book.make({...}), Book.make({...})];
  Book.mergeBatch(objects);
- Large datasets: accumulate and flush periodically:
  var batch = [];
  while (stream.hasNext()) {
    batch.push(Book.make({ ... }));
    if (batch.length > 2000) {
      Book.mergeBatch(batch);
      batch = [];
    }
  }
  if (batch.length > 0) {
    Book.mergeBatch(batch);
  }
- mergeBatch with returnInclude returns specific fields:
  var results = Book.mergeBatch(objectArray, { returnInclude: 'title, isbn' }).objs;
- BatchJob vs MapReduce: use BatchJob when failure scope should be limited to one batch (other batches complete independently). In MapReduce a stuck batch blocks the whole pipeline, e.g. one OOM-causing file stalls the job.
- Batch jobs run as workers and are NOT updatable after dispatch. Never delete many large runs at once; it generates massive batch jobs. Delete one at a time.
- Cross-env data clone (env A to env B, same build): fetch from source with include 'this' paged by limit/offset, strip meta/version/typeIdent, mergeBatch into target in chunks. mergeBatch is atomic per call: one invalid row fails the whole chunk with HTTP 500. On a 500, recursively halve the batch to isolate the bad row(s), load the rest, and log the bad ids. Most common cause is enum/schema drift (source carries an enum value the target build no longer allows). Don't guess a remap; skip and report.
- Enumerate subtypes of a type: `C3.type("Persistable").meta().subTypeMetas()`; each meta has `.name` and `.declaredPkgPath`. The result is a C3 array proxy (use `.each()` or `.toArray()`). Needs EnvAdmin/AppAdmin on `c3 exec`.
- fetchCount via REST returns the integer total directly. A plain fetch's `count` only reflects the returned page size; use fetchCount for true totals.

## C3 Bulk Update mergeAll
- mergeAll(fields, spec) applies the same field values to every entity matching spec.filter without fetching them first, so it is far faster than fetch + loop + merge:
  Loan.mergeAll(
    { status: LoanStatus.Returned },
    { filter: Filter.eq('member.id', memberId).and().gt('dueDate', DateTime.now()) }
  );
- Works for scalar fields and plain references (pass the id), e.g. `{ branch: branchId, shelf: shelfId }`. Computed fields cannot be set.
- Combine conditions with the Filter builder:
  Loan.mergeAll(
    { status: LoanStatus.Overdue },
    { filter: Filter.eq('member.id', memberId).and().intersects('status', [LoanStatus.Open, LoanStatus.Renewed]) }
  );

## C3 CRUD Operations
- All entity types already have fetch, create, merge, remove: never reimplement them.
- JS uses `Book.make({...})` (no c3 prefix); Python uses `c3.Book({...})`.
- CREATE (fails if id exists): Book.make({ title: 'Dune', isbn: '123' }).create()
- UPSERT/partial update: always pass a mergeInclude listing the fields you are setting:
  Book.make({ id: 'B1', title: 'Dune II' }).merge({ mergeInclude: 'title' });
- DELETE: Book.remove(id) or entity.remove()
- withDefaults() fills type-declared defaults before create/merge.
- Batch: Book.mergeBatch(arrayOfObjects, { mergeInclude: 'title, isbn', returnInclude: 'title' }).objs
- Bulk update by filter: Book.mergeAll({ status: 'Active' }, { filter: Filter.eq('shelf.id', id) })
- Bulk delete by filter: Book.removeAll({ filter: Filter.eq('shelf.id', id) }, true) (second arg `true` is the required confirm flag)
- Python:
  entity = c3.Book({ 'title': 'Dune', 'isbn': '123' })
  entity.create()
  c3.Book({ 'id': 'B1', 'title': 'Dune II' }).merge({ 'mergeInclude': 'title' })
  results = c3.Book.fetch({ 'filter': c3.Filter.eq('shelf.id', shelfId), 'include': 'this', 'limit': 100 }).objs

## C3 CRUD Semantics
- create() fails if the id exists. update() fails if it does not and overwrites missing fields with null. upsert() updates or creates and OVERWRITES missing fields with null. merge() updates or creates and PRESERVES fields you did not provide.
  Existing { id: 'X', name: 'Old', value: 10 }, input { id: 'X', name: 'New' }:
  - upsert() gives { name: 'New', value: null } (value wiped)
  - merge() gives { name: 'New', value: 10 }
- Use merge() with a mergeInclude for partial updates, create() for new records, upsert() only when replacing ALL fields.
- C3 has no ACID transactions. Batch operations (createBatch, mergeBatch) process objects independently; one can fail while others succeed, with no rollback. For atomicity use pre-validation, idempotent writes and compensation logic.

## C3 Clearing Stored Fields to Null
- To null a stored field, use merge with an include listing the field; merge honors explicit nulls for included fields.
  BROKEN: Book.update({this:{id:'x', field:null}, include:'field'}) fails FULL-OBJECT validation ('Required field Book.requiredField not set'). Domain update methods with merge semantics silently ignore nulls (HTTP 200, field unchanged).
  FIXED: Book.make({ id: 'x', field: null }).merge({ mergeInclude: 'field' })
  REST: POST /Book?action=merge with {"this":{"id":"x","field":null},"include":"field"}
  Verify with a fetch including the field (absent from payload means null).

## C3 Delete Patterns
- remove() is permanent; there is no soft delete. For soft delete add a boolean field (isDeleted) and filter it out of fetches.
- Single: `Book.remove(id)` or `Book.forId(id).remove()`. Python: `c3.Book.remove(id)`.
- Bulk by filter: `Book.removeAll({ filter: Filter.eq('shelf.id', shelfId) }, true)` (second arg `true` is the required confirm flag).
- remove and removeAll are platform methods on every entity type (Persistable, .vs-cache/platform/src/db/Persistable.c3typ).

## C3 Transactional Create Pattern
- mergeBatch with returnInclude gives you the created ids for dependent records:
  var loans = Loan.mergeBatch(loanBatch, { returnInclude: 'id' }).objs;
  var reminders = loans.map(function(loan) { return Reminder.make({ loan: { id: loan.id }, daysLeft: 7 }); });
  Reminder.mergeBatch(reminders, { mergeInclude: 'loan, daysLeft' });
- Pseudo-transaction for a parent with children: create the parent, try the children, on failure remove children then parent and rethrow. Platform methods only (make, merge, mergeBatch, removeAll, remove); recursiveDelete is a project mixin, not platform.
  var parent = Member.make({ name: name, status: 'Draft' }).create();   // id-less new object: create(); merge() only when the id is known
  try {
    Loan.mergeBatch(loanBatch, { mergeInclude: 'member, book' });
  } catch (error) {
    Loan.removeAll({ filter: Filter.eq('member.id', parent.id) }, true);
    Member.remove(parent.id);
    throw error;
  }

## C3 withField Pattern
- withField returns a NEW copy with one field changed; reassign the result (`vertex = vertex.withField('id', 'x')`). Use it for transient objects (Workflow vertices) and to override a field on a spec: `this.fetch(spec.withField('filter', newFilter))`.
- Do not use withField chains to persist entities. Build with make and merge with mergeInclude so only the intended fields are written:
  BROKEN: Book.make(data).withField('status', StatusEnum.Draft).withField('count', 5).merge();
  FIXED: Book.make({ id: data.id, title: data.title, status: 'Draft', count: 5 }).merge({ mergeInclude: 'title, status, count' });
