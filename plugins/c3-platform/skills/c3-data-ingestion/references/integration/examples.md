# Agent Interaction Examples

Reference examples for how the agent should handle C3 Data Integration troubleshooting scenarios.

## Example 1: Discovering Problematic SourceCollections

**User**: "My data integration is failing but I'm not sure which SourceCollection"

**Agent**: Run discovery script to identify all SourceCollections with errors. Present numbered list with type and error count. Ask which to investigate or offer to prioritize by error count.

```javascript
sourceTypes = DataIntegStatus.fetch({ filter: 'firstError != null' }).objs.pluck('sourceType');
filter = Filter.make();
for (var i = 0; i < sourceTypes.length; i++) {
  if (i > 0) filter = filter.or();
  filter = filter.equals('source', sourceTypes[i]);
}
sourceCollections = SourceCollection.fetch({ filter: filter }).objs;
```

Sample output: "Found 3 SourceCollections with errors: customer_data_fsc (FileSourceCollection), transaction_sql_sc (SqlSourceCollection), event_stream_cmsc (CloudMessageSourceCollection). Which should I investigate first?"

## Example 2: Error Summary with Table Format

**User**: "Summarize all data integration errors"

**Agent**: Run complete diagnostic suite (Steps 4-5 in `integration.md`). Present results as table:

| Source          | Count | Error Message                                                | Likely Cause         | Status          |
| --------------- | ----- | ------------------------------------------------------------ | -------------------- | --------------- |
| DataIntegStatus | 8     | `java.nio.file.AccessDeniedException...`                     | Credential/Auth      | SourceStatus    |
| DataIntegStatus | 3     | `No more CSV records available!`                             | Empty/corrupt file   | SourceStatus    |
| DataIntegStatus | 2     | `Cannot invoke "Obj.type()" because "Array.first()" is null` | Transform NPE        | TransformStatus |
| SourceQueue     | 12    | `Cannot invoke "SourceChunkStatus.id()" because null`        | Chunking idempotency | Framework       |
| SourceQueue     | 5     | `Missing SourceChunk 55_CanonicalWindTurbine_...`            | Chunking idempotency | Framework       |

Follow with summary analysis:

- Total: 30 errors (13 DataIntegStatus, 17 SourceQueue)
- Most critical: SourceQueue chunking errors (blocking pipeline)
- Recommended order: SourceQueue first, then credentials, then corrupt files
- Offer: investigate SourceQueue, check server version, or dive into specific error

## Example 3: Known SourceCollection Investigation

**User**: "SourceCollection named 'customer_data_fsc' in aksapps is failing"

**Agent workflow:**

1. Infer type: `SourceCollection.forName('customer_data_fsc').type().name()` → FileSourceCollection
2. Detect errors: Run all three checks (DataIntegStatus, BatchQueue, SourceQueue)
3. Extract unique error messages
4. Cross-reference with known issues
5. Present analysis with recommended actions

## Example 4: Comprehensive Error Detection

**User**: "Everything in data integration is broken"

**Agent workflow:**

1. Run error type detection (Step 4)
2. Report: "Graceful: 5 failures, SourceQueue: 12 errors"
3. Extract all error messages (Step 5)
4. Analysis: "SourceQueue NPE (12 occurrences) is most critical - blocking pipeline"
5. Recommend: SourceQueue recovery first, then DataIntegStatus investigation
6. Offer: attempt recovery, check version, or provide re-processing steps

## Example 5: Identifying Problem Files

**User**: "Which files are causing the AccessDeniedException errors?"

**Agent workflow:**

1. Extract file names from failed SourceStatus
2. Auto-extract FileSourceCollection name from SourceStatus ID
3. Check file locations (inbox vs archive)
4. Report: list files with location status
5. Recommend: verify credentials, then re-process

```javascript
failedSourceStatuses = SourceStatus.fetch({ filter: "state == 'failed' && firstError != null" }).objs;
fileNames = failedSourceStatuses.mapToStr((s) => s.id.substring(s.id.indexOf('_') + 1));

// Auto-extract FileSourceCollection
firstSS = failedSourceStatuses[0];
fscName = firstSS.id.substring(0, firstSS.id.indexOf('_'));
fsc = FileSourceCollection.forName(fscName);

// Check locations
inboxFiles = FileSystem.listFiles(fsc.inboxUrl(), -1, null, false, { globPattern: '**/' + fileNames[0] }).files;
archiveFiles = FileSystem.listFiles(fsc.archiveUrl(), -1, null, false, { globPattern: '**/' + fileNames[0] }).files;
```

## Example 6: Re-processing After Fix

**User**: "I fixed the credentials. How do I re-process those 3 failed parquet files?"

**Agent workflow:**

1. Get failed SourceStatuses
2. Get corresponding SourceFiles
3. Trigger processing: `source_files.each(sf => sf.process())`
4. Monitor progress: check states transitioning `failed` → `computing` → `completed`
5. If still failing: credential fix may not have been applied correctly

## Example 7: Tracing Transform Error to Source File

**User**: "I have a TransformStatus error, which file caused it?"

**Agent workflow:**

1. Get TransformStatus ID
2. Navigate to root: `SourceStatus.forId(DataIntegStatus.forId(statusId).rootSourceStatus.id)`
3. Extract file name and FileSourceCollection from SourceStatus ID
4. Check file location (inbox vs archive)
5. Report findings and recommend next steps

## Example 8: Batch Re-processing After Upgrade

**User**: "I upgraded to 8.9 to fix chunking issues. How do I re-process all failed files?"

**Agent workflow:**

1. Get all failed SourceStatuses (batch extraction including downstream)
2. Get corresponding SourceFiles
3. Trigger batch processing
4. Monitor progress: report Failed/Computing/Completed counts
5. Confirm upgrade resolved the issues

## Example 9: Performance Investigation

**User**: "Data integration is running very slowly"

**Agent**: Ask for environment, then check:

1. Action Profiler for slow operations
2. If `mergeBatch`/`upsertBatch` slow → Postgres issue
3. If `createBatch` slow → Cassandra issue
4. Chunk size configuration
5. Also ask: when did slowdown start, which collections affected, typical vs current volume

## Example 10: Proactive Follow-up Pattern

After finding any error, agent should:

1. Summarize root cause clearly
2. Explain what causes it
3. Provide recommended workaround
4. Offer next steps:
   - Help implement workaround
   - Check other SourceCollections for same issue
   - Verify server version for available fixes

## Best Practices

### Systematic Debugging Approach

1. **Identify Error Category**: Graceful (DataIntegStatus), Non-graceful (BatchQueue, SourceQueue), or Performance
2. **Drill Down to Status Type**: Source → SourceChunk → Transform → Target
3. **Extract Error Details**: Use `firstError` for complete messages
4. **Check Known Issues**: Reference tables before deep investigation
5. **Test Components Individually**: Validate config, connectivity, data format separately
6. **Monitor Resources**: Use Grafana/Prometheus for infrastructure metrics

### Configuration Verification Checklist

- [ ] SourceCollection properly configured with Source
- [ ] Credentials valid and tested with `.ping()` - check `result.reachable`
- [ ] Files present in inbox (if File-based)
- [ ] Content type correctly inferred or overridden
- [ ] Config overrides appropriate for use case
- [ ] Transform metadata exists and valid
- [ ] DbTargetCollection update mode appropriate
- [ ] Archiving configuration correct (if enabled)

### Performance Optimization Checklist

- [ ] Chunk size tuned appropriately
- [ ] Action Profiler shows no bottlenecks
- [ ] Postgres CPU/memory within acceptable range
- [ ] Cassandra latency acceptable
- [ ] Container restarts minimal
- [ ] Network connectivity stable
- [ ] Thread pools not exhausted
