# BatchJob, MapReduce, async, cron, workflow, timeseries, migration

## C3 BatchJob Pattern
- Three types per job: MyBatchJob extends BatchJob<Job, Options, Batch>, MyJobOptions, MyJobBatch. Three methods: doStart (split into batches), processBatch (per batch), allComplete (optional summary; keep it light).
- doStart: stream with fetchObjStream() and an ArrayBuilder, schedule with job.scheduleBatch(), and ALWAYS builder.clear() after each batch or memory explodes:
  var stream = Book.fetchObjStream({ filter: myFilter, include: 'this' });
  var builder = ArrayBuilder.make();
  while (stream.hasNext()) {
    builder.add(stream.next().id);
    if (builder.size() >= chunkSize) {
      job.scheduleBatch(MyJobBatch.make({ ids: builder.build() }));
      builder.clear();
    }
  }
  if (builder.size() > 0) { job.scheduleBatch(MyJobBatch.make({ ids: builder.build() })); }
- processBatch: batch operations, never per-object merge. Build partial objects and merge with mergeInclude:
  function processBatch(job, options, batch) {
    var updates = [];
    batch.ids.each(function(id) {
      updates.push(Book.make({ id: id, status: 'Processed' }));
    });
    Book.mergeBatch(updates, { mergeInclude: 'status' });
  }
- Batch size guide: under 1K records 100-200, 1K-10K 200-500, 10K-100K 500-1000, 100K+ 1000-5000. Start small, raise until about 70% resource utilization.
- Reruns must not append: deterministic ids + mergeBatch, and stale rows by ids written this run, never timestamp comparison.
- Never fetch with limit -1 in doStart; stream with fetchObjStream.
- Log with C3.logger created inside the function (see Utility Functions), never console.log.

## C3 MapReduce Pattern
- `type MyJob extends MapReduce<EntityType, KeyType, IntermediateType, FinalType>` with two methods: map(batch, objs, job, subBatch) returns a {key: value} object; reduce(outKey, interValues, job) returns an array.
  function map(batch, objs, job, subBatch) {
    var resultMap = {};
    objs.each(function(obj) {
      var key = obj.category;
      if (!resultMap[key]) resultMap[key] = [];
      resultMap[key].push({ count: 1, value: obj.amount });
    });
    return resultMap;   // always return it, even if empty
  }
  function reduce(outKey, interValues, job) {
    var total = 0, count = 0;
    interValues.each(function(v) { total += v.value; count += v.count; });
    return [ResultType.make({ category: outKey, total: total, count: count })];   // must be an array
  }
- Composite keys: delimited strings, e.g. `region + '|' + product`.
- Batch size 50-200. Include only the fields you need. One OOM-causing item blocks the entire job (BatchJob limits failure to one batch).

## C3 AsyncAction Pattern
- ASYNC EXECUTION via InvalidationQueues:
  // JavaScript
  var spec = AsyncActionSpec.make({ typeName: 'MyType', action: 'myLongRunningMethod', args: { param1: 100 } });
  var action = AsyncAction.submit(spec);
  action.hasCompleted();  // poll
  var result = action.result;
  
  // Python
  spec = c3.AsyncActionSpec({ 'typeName': 'MyType', 'action': 'myLongRunningMethod', 'args': { 'param1': 100 } })
  action = c3.AsyncAction.submit(spec)
  action.hasCompleted()
- QUEUE MANAGEMENT:
  InvalidationQueue.countAll()  // view all queues
  ActionQueue.errors()          // view errors
  ActionQueue.recoverFailed()   // retry failed entries
  ActionQueue.pause() / .resume()
  BatchQueue.errors(null, null, 100)  // batch job errors
  SourceQueue.errors()          // data integration errors
  SourceQueue.recoverFailed()   // retry DI failures
- INVESTIGATION ORDER for DI failures: Check BatchQueue errors FIRST (syncing), then SourceQueue (processing). BatchQueue errors block SourceQueue.

## C3 CronJob Pattern
- TWO STEPS: 1) Define type with logic, 2) Create CronJob with method + schedule
- The CronJob is a seed file at `seed/CronJob/<cronJobId>.json` (platform type, so plain `CronJob`, no package prefix; not `data/CronJob/`), one object per file:
  {
    "id": "library-overdue-scan",
    "name": "Library Overdue Scan",
    "action": { "typeName": "Library.Loan", "actionName": "scanOverdue" },
    "scheduleDef": { "cronExpression": "0 0 2 * * ?", "skipOverdue": true },
    "inactive": false
  }
  The action is a method declared on the type (and granted). After sync run `Pkg.upsertAllSeed()` and confirm with `CronJob.forId('<cronJobId>').get()`.
  
  SCHEDULE FORMAT (6-7 fields): Seconds Minutes Hours Day-of-month Month Day-of-Week [Year]
  
  EXAMPLES:
  0 15 10 * * ?      → 10:15 AM every day
  0 0/5 14 * * ?     → every 5 min from 2-2:55 PM daily
  0 15 10 ? * 6L     → 10:15 AM last Friday of month
  0 0 12 1/5 * ?     → noon every 5 days
  
  NOTE: 'every 2 weeks' not directly supported — approximate with 1st and 15th

## C3 Workflow API
- Workflow.make({ vertices, edges, finallyVertex, name, id }) builds a multi-step pipeline of Action and Conditional vertices connected by port edges; `finallyVertex` handles a failure of any vertex.
  var step1 = Workflow.Action.fromAction(
    PartiallyAppliedAction.make({ typeName: 'Loan', actionName: 'sendNotice', args: {} }, true),
    'SEND_NOTICE', null, ['out']);
  step1 = step1.withField('id', step1.name + '_' + Str.randomUuid());
  var step2 = Workflow.Action.fromAction(
    PartiallyAppliedAction.make({ typeName: 'Loan', actionName: 'closeLoan', args: {} }, true),
    'CLOSE_LOAN', null, ['out']);
  step2 = step2.withField('id', step2.name + '_' + Str.randomUuid());
  var edge = Workflow.makeEdge(step1.port('out'), step2.port('$start'));   // $start is the standard input port
  var wf = Workflow.make({ vertices: [step1, step2], edges: [edge], name: 'loanClose', id: 'loanClose_' + loanId });
  wf.merge({ mergeInclude: 'vertices, edges, name' });
  return wf.start();
- Conditional (wait/check): Workflow.Conditional.fromCondition(function(args) { return Loan.isReturned(args.input.loan.id); }, {}, ['input'], 'WAIT_RETURN', true, '30m'); its pass port is `$true`.
- Failure handler: Workflow.Action.fromActionRef(PartiallyAppliedAction.make({...}, true)), then give it a name and id with withField.
- withField returns a new object (these are transient workflow objects, not persisted entities); reassign the result. For deterministic ids, check `Workflow.forId(id)` and start the existing one instead of building a duplicate.

## C3 Timeseries Pattern
- Header type mixes TimedDataHeader<DataPoint> or IntervalDataHeader<DataPoint>; data point type mixes TimedDataPoint<Header> or IntervalDataPoint<Header> with @db(datastore='kv', partitionKeyField='parent', persistenceOrder='start').
- Field treatment via @ts(treatment='...'): instantaneous (temperature, speed) RATE or AVG; cumulative (energy, cost) INTEGRAL or SUM; state held until changed PREVIOUS; snapshot without carry-forward LATEST.
- Query with tsEval and always normalized.data, wrapped in an aggregation:
  Header.tsEval({ filter: f, projection: 'avg(normalized.data.temperature)', interval: 'HOUR', start: s, end: e });
- Never query raw data.field. Convert integer series with toDoubleTimeseries() before arithmetic. Do not use fromObjStream on @ts types; use tsEval. Multiple series need a double aggregation: avg(avg(normalized.data.temp)).

## C3 Schema Migration
- Type mixes SchemaUpgrade; functions are named somethingMeaningful_n with n sequential from 1, no gaps:
  type LibrarySchemaUpgrade mixes SchemaUpgrade {
    upgradeLoan_1: function()
    upgradeMember_2: function()
  }
- Upgrades run automatically at the end of app deployment and must be idempotent. Private helpers are ignored for version counting.
- SchemaMigrationCommon operations: tableExists, columnExists, addVarcharColumn, addClobColumn, addNumericColumn, addTimestampColumn, dropColumn, renameColumn, mergeColumn, deleteTableRows, resetSchema (DELETES ALL DATA), insertNewBaseType, copyFromOldSchemaToExtendableType, moveExtendedType, updateReferences, updateIds, batchIds, scheduleBatchJob, scheduleMapReduce.
