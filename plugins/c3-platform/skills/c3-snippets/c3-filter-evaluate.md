# Filter, evaluate, sort, expressions, dates

## C3 Filter API
- Filter is a builder: `Filter.eq('field', v).and().ne('other', v2)`.
- Operators: eq, ne, gt, ge, lt, le, exists (non-null), intersects(field, values) (IN; the way to OR on one field), startsWith, endsWith, contains, containsIgnoreCase, not(). It is ge/le, not gte/lte (those throw "Cannot find function"), and there is no like(); use startsWith/contains.
- Names are case-sensitive in builders and filter strings: `startswith` fails "Invalid function", `startsWith` works (also endsWith, contains, containsIgnoreCase, lowerCase, upperCase, length, exists; all verified on 8.11). Python builder: c3.Filter.eq/ne/gt/ge/le/lt/exists/intersects/startsWith/endsWith/contains/containsIgnoreCase/not_ then .and_()/.or_(); no gte, lte, between.
- Combine with .and(), .or(); group with .lp()/.rp() or .paren(filter). Missing .rp() causes silent filter errors.
- `||` does not work in filter strings; use Filter.intersects.
- Nested fields use dots: `Filter.eq('shelf.branch.id', branchId)`.
- Enum values use the display string: `Filter.eq('status', 'Past Due')`.
- Build filters with the builder. Never interpolate user or variable text into filter strings; use Filter.eq/intersects/containsIgnoreCase with the value as an argument.
- Filter.fromString(str) parses a raw filter string; Filter.lit(str) wraps one for combining with the builder. Always wrap an incoming filter string: `Filter.eq('shelf.id', id).and().paren(Filter.lit(spec.filter))`.
- Python passes filters as strings: `c3.Book.fetch({'filter': 'status == "Available"'})`.
- Examples:
  Filter.eq('rank', 5).and().eq('role', 3)
  Filter.intersects('status', ['Draft', 'Under Review', 'Pending'])
  Filter.exists('shelf').and().exists('title')
  Filter.ge('copies', 0).and().le('copies', 30)
  Filter.eq('branch', 'Main').and().lp().eq('rank', 5).or().eq('rank', 6).rp()
  filter.and().not().intersects('status', ['Lost'])   // NOT IN
- Date within range (start <= t <= end, end may be null for ongoing): `Filter.le('startDate', t).and().paren(Filter.ge('endDate', t).or().not().exists('endDate'))`.
- Case-insensitive search: `Filter.containsIgnoreCase('title', searchText)` (field, infix). Use it instead of persisting a lowercased copy of the field.
- Build from optional conditions:
  var conditions = [];
  if (startDate) conditions.push(Filter.ge('dueDate', startDate));
  if (endDate) conditions.push(Filter.le('dueDate', endDate));
  if (status) conditions.push(Filter.eq('status', status));
  var filter = null;
  conditions.forEach(function(cond) { filter = filter ? filter.and().paren(cond) : cond; });
- OR over N dynamic filters:
  var filterToUse = baseFilter;
  var first = true;
  items.each((item) => {
    if (first) { first = false; filterToUse = filterToUse.and().lp().paren(item.filterExpression); }
    else { filterToUse = filterToUse.or().paren(item.filterExpression); }
  });
  filterToUse = filterToUse.rp();   // baseFilter AND ((f1) OR (f2) OR (f3))
- Check which field is the direct parent before filtering by hierarchy; `parent.id` may not point where you expect.

## C3 Evaluate API
- evaluate() is server-side aggregation, like SQL SELECT projection FROM Type WHERE filter GROUP BY group. It returns an EvaluateResult whose `.tuples` hold rows of `.cells`. Use it instead of fetch loops or fetchCount in a loop; one evaluate() can replace many fetch/fetchCount calls.
- Spec: `{ filter, projection, group, order, limit }`. Projection supports count(), count(id), sum(expr), avg(field), unique(field), raw fields. Every column in `group` and `order` must also appear in `projection`.
- `limit` caps result tuples (grouped rows), not input rows; raise it (e.g. 70000) when there are many groups.
- Reading results: cells are indexed in projection order; `.str` for strings, `.number` for numbers (wrong accessor gives undefined). When nothing matches, a grouped evaluate returns no tuples (null or empty), but an ungrouped aggregate still returns one tuple whose `sum()`/`avg()` cells are null (count() gives 0), so null-check the cell itself, not just `.tuples`; in Python, `tuples[0].cells[0]` is None, not an object with `.number` None.
- Count by group:
  var tuples = Loan.evaluate({ filter: myFilter, projection: 'status, count()', group: 'status' }).tuples;
  var result = {};
  if (tuples) { tuples.each((t) => { result[t.cells[0].str] = t.cells[1].number; }); }
- Conditional sum, several metrics in one call (a Filter inside a ternary):
  var openFilter = Filter.eq('status', 'Open');
  var lateFilter = Filter.eq('status', 'Past Due');
  var tuples = Loan.evaluate({
    filter: baseFilter,
    projection: `member.id, count(id), sum(${openFilter} ? 1 : 0), sum(${lateFilter} ? 1 : 0)`,
    group: 'member.id',
  }).tuples;
- Distinct values: `Loan.evaluate({ projection: 'unique(member.id)', filter: f }).tuples` (one cell per unique value).
- Single aggregate (no group): `Loan.evaluate({ filter: f, projection: 'sum(renewals)' })?.tuples[0]?.cells[0]?.number || 0`
- Precompute heavy aggregations into a cache entity: run the evaluate, mergeBatch the rows in chunks of about 2000 with deterministic ids (group values joined), and have the UI read the cache entity.
- Dynamic type: `Type.fromString(typeName).evaluate(spec)`.
- Python: `c3.Book.evaluate({'projection': 'avg(copies), shelf.id', 'group': 'shelf.id', 'filter': c3.Filter.exists('copies')})`; `.to_pandas()` on the result for analytical work.
- Decision: need raw objects, fetch(); counts, sums or distinct values, evaluate(); N+1 or fetchCount in a loop, evaluate() with GROUP BY.

## C3 Order and Sort Expressions
- `order: 'title'` ascending, `order: 'descending(title)'` descending; works in fetch and evaluate.
- Case-insensitive sort: `order: 'descending(lowerCase(title))'`. `lowerCase` is the function that works (verified on 8.9.1); toLowerCase, lower, downCase and toLower all error 'Invalid function'. No schema change, no stored calc; pair with Filter.containsIgnoreCase for search.
- A collection-traversal path cannot be an order key; order on a scalar field of the entity itself.

## C3 Expression Engine Functions
- NUMERIC: abs, ceil, floor, round(number, decimals), max, min, random, sqrt, number(string), int(string), double(string)
  
  DATE/TIME: year, month, day, hour, minute, second, millis, dateTime(string, format), plusYears/Months/Days/Hours, minusYears/Months/Days/Hours, dateDiff(dt1, dt2, unit), now(), startOfMonth/Year, endOfMonth/Year
  
  STRING: concat, contains, containsIgnoreCase, startsWith, endsWith, length, lowerCase, upperCase, trim, split(string, delimiter), join(array, delimiter), replace(string, old, new), substring(string, start, length)
  
  BOOLEAN: and, or, not, exists
  
  ARRAY/MAP: size, isEmpty, contains(array, element), indexOf, slice(array, start, length), reverse, unique, keys(map), values(map)
  
  AGGREGATION: avg, sum, min, max, count, median, stddev, variance
  
  REFERENCE: type(value), typeName(value), isA(value, type)
  
  TRANSFORM-SPECIFIC: multiply(a, b)
- CUSTOM EXPRESSION ENGINE FUNCTIONS:
  type CustomFunc mixes ExpressionEngineFunction {
    myFunc: function(a: int, b: int): int js-server
  }
  
  Usable in: stored calc fields, read calc fields, canonical transform expressions, metric expressions.
  Example: z: int stored calc 'myFunc(x, y)'

## C3 DateTime Operations
- JS: DateTime.now(); Python: c3.DateTime.now(). Field type in .c3typ is `datetime`.
- Construct and convert:
  var d = DateTime.fromString('2025-01-15T00:00:00.000Z');
  var iso = d.toString();
  var ms = d.millis;   // a property; there is no toMillis()
  var fromMs = DateTime.fromMillis(1700000000000);
  var parsed = DateTime.parseLocal('30000101', 'yyyyMMdd');
  var later = DateTime.fromString('2025-06-01').plusDays(30);
- DateTime.deltaMillis(start, end) returns end minus start in milliseconds:
  var diffMs = DateTime.deltaMillis(DateTime.now(), loan.dueDate);
  var dueInDays = Math.ceil(diffMs / (1000 * 60 * 60 * 24));
- Python: `c3.DateTime.fromString('2025-01-15T00:00:00.000Z')`; `str(my_datetime)` for the ISO string.
