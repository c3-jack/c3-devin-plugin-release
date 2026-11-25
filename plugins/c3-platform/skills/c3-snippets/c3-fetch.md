# Fetch, streaming, performance

## C3 Fetch Patterns
- fetch returns a FetchResult: `.objs`, `.count` (page size), `.hasMore`. `.first()` returns the first object or null. FetchResult has no `.each()`; iterate `.objs.each(cb)`.
- Always pass include: 'this' (without it you only get ids). Reference fields need their own include: 'this, shelf.this, shelf.branch.this'.
- Sort: order: 'title' or order: 'descending(title)'. Paging: limit + offset.
- forId(id) returns a stub; load with .get('this') or .get('field1, field2').
- fetchCount({ filter }) returns just the integer.
- Examples:
  var filtered = Book.fetch({
    filter: Filter.eq('shelf.id', shelfId).and().eq('status', 'Available'),
    include: 'this, shelf.this',
    limit: 100,
    order: 'title',
  }).objs;
  var one = Book.fetch({ filter: Filter.eq('isbn', '123'), include: 'this' }).first();
  var count = Book.fetchCount({ filter: Filter.eq('status', 'Available') });
  var page2 = Book.fetch({ include: 'this', limit: 50, offset: 50 }).objs;
- Cursor-style paging: `while (result.hasMore) { result = Book.fetch({ ...spec, offset: offset += limit }); }`
- Choosing the call:
  - fetch(): FetchResult {objs, count, hasMore}; when you need objects (small pages, or the frontend via c3Action).
  - fetchObjStream(): StreamingIterator; backend-only walks over many records, or transform/write-back in batches.
  - evaluate(): aggregation (count, sum, avg, min, max, unique, GROUP BY); always preferred over fetch + counting.
  - fetchCount(): integer only.
  - fetchArrowStream(): Arrow batches, in Python for pandas/numpy.
- No limit -1 for large or growing tables: it loads everything into memory (OOM). The UI paginates with limit/offset plus fetchCount; backend code that must walk everything streams with fetchObjStream.

## C3 Fetch Count Is Page Size Not Table Total
- `count` on a fetch result is the number of objects in the page that came back, not the table total. On a 30-row table:
  fetch {"limit": 10}  -> objs.length 10, count 10, hasMore true
  fetchCount {}        -> 30
  `hasMore` true means `count` is a page size.
- BROKEN: a Kendo Grid whose `total` comes from the fetch result. The pager shows `1 - 10 of 10 items` and hides every row past page one; build, lint and TypeScript all pass.
  setTotalCount(res?.count || 0);
  FIXED: take the total from an independent fetchCount, in parallel, with the SAME filter in both calls (a count call that omits the filter is the same bug):
  const [res, total] = await Promise.all([
    c3Action('Book', 'fetch', { filter, limit: pageSize, offset: skip, include: 'this', order: 'title' }),
    c3Action('Book', 'fetchCount', { filter }),
  ]);
  setRows(res?.objs || []);
  setTotalCount(total ?? 0);
- fetchCount returns a bare number. When the entity has a user-scoped fetch, use its userFC companion for the count (see userFetch Pattern).
- A paged grid is not verified until someone clicks to page 2 and reads the pager's item count.

## C3 Streaming fetchObjStream
- fetchObjStream takes the fetch spec (filter, include, order) and returns a lazy iterator. Backend-only (js-server, py, py-server); the frontend cannot call it and must paginate with fetch.
  var stream = Book.fetchObjStream({ filter: filter, include: 'id, title' });
  while (stream.hasNext()) { var book = stream.next(); }
- Canonical large transform: stream, accumulate, flush with mergeBatch (memory stays at about one batch):
  var batch = [];
  while (stream.hasNext()) {
    var b = stream.next();
    batch.push(ArchivedBook.make({ id: b.id, title: b.title }));
    if (batch.length >= 2000) { ArchivedBook.mergeBatch(batch, { mergeInclude: 'title' }); batch = []; }
  }
  if (batch.length > 0) { ArchivedBook.mergeBatch(batch, { mergeInclude: 'title' }); }
- Include only the fields you need, not 'this'. Check `!stream || !stream.hasNext()` before iterating; it can be null when nothing matches. You cannot stream non-persistable fields.
- Python: `for obj in c3.Book.fetchObjStream({'filter': f, 'include': 'this'}):`. fetchArrowStream returns Arrow batches for pandas/numpy.
- Dynamic type: Type.fromString(typeName).fetchObjStream({ filter: Filter.eq(field, value) }).
- Which call: under 2k objects use fetch; 2k-10k fetch with limit/offset; 10k-50k fetchObjStream (plus mergeBatch to write back); 50k+ BatchJob or MapReduce; any counts or sums use evaluate. A java.util.ConcurrentModificationException has been seen on fetchObjStream of batch-queue entry types; retry.

## C3 Performance Best Practices
- Never call fetch, fetchCount, evaluate, forId, merge or remove inside a loop. Batch.
  BROKEN: ids.forEach(function(id) { Book.forId(id).get('this').withField('status', 'Lost').merge(); });
  FIXED: one filtered fetch, then one mergeBatch that writes only the changed field:
  var stream = Book.fetchObjStream({ filter: Filter.intersects('id', ids), include: 'id' });
  var batch = [];
  while (stream.hasNext()) {
    batch.push(Book.make({ id: stream.next().id, status: 'Lost' }));
    if (batch.length >= 2000) { Book.mergeBatch(batch, { mergeInclude: 'status' }); batch = []; }
  }
  if (batch.length > 0) { Book.mergeBatch(batch, { mergeInclude: 'status' }); }
- Deletes: one `Book.removeAll({ filter: Filter.intersects('id', ids) }, true)`, not remove() in a loop.
- Counts per key: one evaluate with GROUP BY, not fetchCount per key.
  var rows = Book.evaluate({ filter: Filter.intersects('genre', genres), projection: 'genre, count(id)', group: 'genre', limit: 70000 }).tuples;
  rows.each(function(t) { counts[t.cells[0].str] = t.cells[1].number; });
  Set limit high (70000+) on grouped evaluate or the result is truncated.
- Related data: use include ('this, shelf.this') in the one fetch, not forId per row. Deep includes ('a.b.c.children.this') blow up query cost; prefer a few targeted fetches.
- Size thresholds: default fetch limit 2000; keep under about 10-20k objects in memory per operation, 50k+ risks OOM. Past 10k records stream (fetchObjStream); past 50k use BatchJob or MapReduce. mergeBatch default batch 2000; lower it on OOM, raise it if batches finish in seconds.
- Aggregations (dashboard counts, breakdowns, unique value lists) belong in evaluate (count, sum, unique), never fetch-and-loop.
- Frontend: debounce search input (300ms), use fetchCount for totals, unique() via evaluate for dropdown options, and one fetch with include rather than chained calls.
- Types with 1M+ rows: add an index for the query pattern, `@db(index+=['field1, field2'])`.
- Picking a processing tool: bulk updates/ETL = BatchJob (isolates failures per batch); distributed map+reduce = MapReduce (a stuck batch blocks everything); dependent steps = Workflow; recurring = CronJob; large read-only scan = fetchObjStream; aggregate at any scale = evaluate.
- Python and the JVM share a container; a burst of Python processes can OOM-kill the JVM. In Python analytics use evaluate/eval (then to_pandas) rather than fetch (about 7x slower on large sets).
