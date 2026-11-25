# C3 Data Integration Troubleshooting

Systematic debugging guide for C3 Data Integration pipeline issues.

## Pipeline Overview

```
Raw File → SourceCollection → Source/Canonical Type → Transform → Target Entity
```

1. **SourceCollection** — groups data from a SourceSystem (files, SQL, cloud messages, APIs)
2. **Source type** — transient type mapping raw file columns to fields (`mixes Source`)
3. **Canonical type** — optional intermediate type for multi-step transforms (`mixes Canonical<T>`)
4. **Transform** — metadata mapping source fields to target entity fields (for authoring details, see `../transform/transform.md`)
5. **Target entity** — persistable entity type stored in the database

**Status Types:** SourceStatus → SourceChunkStatus → TransformStatus → TargetStatus

> **Disambiguation:** For any transform authoring request ("generate a transform", "map my data to X"), start from `../transform/transform.md` for standalone transform authoring; the broader DI pipeline context lives here.

## Quick Summary Command

If user asks for a **summary** (e.g., "summarize all errors", "show me all DI errors"):

1. Run the error detection and extraction from Steps 4-5 below
2. Present results as a table with columns: Source | Count | Error Message | Likely Cause | Status
3. Provide summary analysis: total counts, most critical issues, root cause, investigation order
4. Offer next steps: which error to investigate, suggest starting with BatchQueue if present

## Standard Investigation Workflow

### Step 0: Identify the Runtime Type (ALWAYS FIRST)

**Before any type-specific operation**, identify the actual runtime type of the SourceCollection programmatically. Do this **even if the user tells you the type** and **even if the collection name makes the type obvious** — always verify programmatically.

```javascript
var sc = SourceCollection.forName('MyCollection');
var typeName = sc.type().name(); // e.g. "FileSourceCollection", "SqlSourceCollection", or "CloudMessageSourceCollection"
```

This determines which type-specific APIs to use (e.g., `ping()`, `readObjs()`, `inferSourceType()`). Never call type-specific methods before confirming the runtime type — a `CloudMessageSourceCollection` and a `FileSourceCollection` have different APIs and diagnostics.

> **Common mistake:** Skipping `type().name()` because the collection name implies the type (e.g., assuming `CanonicalWindTurbineMeasurement` is a `FileSourceCollection` without checking). **Always run `type().name()` first — no exceptions.**

### Step 1: Identify Problematic SourceCollections

If user hasn't specified a SourceCollection:

```javascript
// Get all failed DataIntegStatuses
failedStatuses = DataIntegStatus.fetch({ filter: "state == 'failed'" }).objs;

// If failures exist, extract SourceCollection names
statusIds = failedStatuses.mapToStr((s) => s.id);
sourceFiles = SourceFile.fetch({ filter: Filter.make().intersects('id', statusIds) }).objs;
sourceCollectionNames = sourceFiles.mapToStr((sf) => sf.sourceCollectionName).unique();
```

- Present list to user, ask which to investigate
- If no failures: ask user for specific collection or check all with `SourceCollection.fetch({limit: -1}).objs`

### Step 2: Ask Clarifying Questions

Once SourceCollection identified: when did issue start? What symptoms?

### Step 3: Infer SourceCollection Type

```javascript
SourceCollection.forName('COLLECTION_NAME').type().name();
// Result: FileSourceCollection, SqlSourceCollection, or CloudMessageSourceCollection
```

Route to type-specific diagnostics. Do NOT ask user for the type. (This is also required as **Step 0** — ensure it was already run before reaching this step.)

### Step 4: Detect Error Type (Always Run All Three)

```javascript
// Graceful errors
gracefulErrors = DataIntegStatus.fetch({ filter: "state == 'failed'" }).objs;
gracefulErrorCount = gracefulErrors.length;

// BatchQueue errors (syncing phase) - filter for FileSystemBatchJob
allBatchQueueErrors = BatchQueue.errors(null, null, 100);
batchQueueErrors = allBatchQueueErrors.filter((e) => e.detail.errorMsg.includes('FileSystemBatchJob'));
batchQueueErrorCount = batchQueueErrors.length;

// SourceQueue errors (processing phase)
sourceQueueErrors = SourceQueue.errors();
sourceQueueErrorCount = sourceQueueErrors.length;
```

**Interpretation:**

- `gracefulErrorCount > 0` → Investigate DataIntegStatus (Section 1.A in [investigation-details.md](investigation-details.md))
- `batchQueueErrorCount > 0` → Syncing phase errors; try `BatchQueue.recoverFailed()`
- `sourceQueueErrorCount > 0` → Processing phase errors; try `SourceQueue.recoverFailed()`
- **All zero** → Check for statuses stuck in 'initial' state or empty inbox
- **Multiple queues** → Investigate BatchQueue first (syncing must succeed before processing)

### Step 5: Extract Error Messages

```javascript
// From DataIntegStatus
dataIntegErrors = DataIntegStatus.fetch({ filter: 'firstError != null' }).objs.pluck('firstError').unique();

// From BatchQueue (FileSystemBatchJob only)
batchQueueErrors = BatchQueue.errors(null, null, 100)
  .filter((e) => e.detail.errorMsg.includes('FileSystemBatchJob'))
  .map((e) => e.detail.errorMsg)
  .unique();

// From SourceQueue
sourceQueueErrors = SourceQueue.errors()
  .map((e) => e.detail.errorMsg)
  .unique();
```

Cross-reference errors with [known-issues.md](known-issues.md) for matching patterns and workarounds.

### Step 6: Run Type-Specific Diagnostics

Based on SourceCollection type, run targeted diagnostics from [investigation-details.md](investigation-details.md).

## Common Issue Quick Reference

### Statuses Stuck in Initial State

**Root Cause:** Sync was triggered without processing.

**Quick Fix (process only stuck files):**

```javascript
initialStatuses = SourceStatus.fetch({ filter: "state == 'initial'" }).objs;
source_files = SourceFile.fetch({
  filter: Filter.make().intersects(
    'id',
    initialStatuses.mapToStr((s) => s.id)
  ),
}).objs;
source_files.each((sf) => sf.process());
```

**Prevention:** Use `SourceCollection.forName("COLLECTION_NAME").process(DataIntegSpec.make({process: true}))` to sync and process together. Spec is not needed in c3 server 8.9+.

### Files in Inbox but No SourceStatuses Created (Missing Source Type)

**⚠️ Check this FIRST before attempting any sync or process commands.**

When a `FileSourceCollection` has files in the inbox but zero `SourceStatus` records are created, the most common root cause is that **no source type has been linked** to the collection (`source` field is `null`). Calling `syncAll` or `SourceFile.processAll()` without a source type will fail with a null reference — do NOT call either until the source type is configured.

**Step 1 — Confirm source field is null:**

```javascript
fsc = FileSourceCollection.forName('COLLECTION_NAME');
fsc.source; // null means no source type linked — this is the root cause
```

**Step 2 — Infer the schema from the uploaded files:**

If the user doesn't already have a source type, infer the schema from the files already in the inbox:

```javascript
fsc = FileSourceCollection.fetch({
  filter: "name == 'COLLECTION_NAME'",
  include: 'this, sourceSystem',
  limit: 1,
}).objs[0];
fsc.inferSourceType(); // reads file headers and suggests field definitions
```

Then create the source type file at `src/source/SourceMyEntity.c3typ` based on the output:

```c3typ
type SourceMyEntity mixes Source {
  // fields from inferSourceType() output
}
```

If the user **already has a source type defined**, skip the `inferSourceType()` step and proceed directly to Step 3 with their type name.

**Step 3 — Link the source type to the collection:**

```javascript
FileSourceCollection.make({ name: 'COLLECTION_NAME', source: 'SourceMyEntity' }).upsert();
```

**Step 4 — Re-trigger sync and process together** (after the package deploys):

```javascript
SourceCollection.forName('COLLECTION_NAME').process(DataIntegSpec.make({ process: true }));
// On c3 server 8.9+ the spec argument is not needed.
```

> **Never use `SourceFile.processAll()` or `syncAll` here.** `SourceFile.processAll()` affects ALL collections system-wide. `syncAll` with a null source type causes a null reference error.

### No Errors But Nothing Processing

Check if inbox has files:

```javascript
fsc = FileSourceCollection.forName('COLLECTION_NAME');
inboxFiles = FileSystem.listFiles(fsc.inboxUrl()).files;
```

If empty: no files to process. If files exist but no statuses: first verify the `source` field is not null (see section above), then check whether sync has been triggered.

### Connectivity Testing

**When the user asks to "test connectivity", "check connectivity", "ping", or "test the connection":**

Execute the ping call **immediately** — do not ask for permission first. `ping()` is a read-only diagnostic with no side effects.

> **CRITICAL behavioral rules for connectivity testing:**
>
> - NEVER say "I don't have the ability to execute", "I don't have direct access", or "I apologize — I can't execute".
> - NEVER ask "Would you like me to run this?", "Would you like me to run these checks?", or "Shall I execute this?" for read-only diagnostics.
> - Present the code as concrete steps the user should run. Report expected results directly.
> - Do NOT frame the response as needing user permission for `ping()`, `type().name()`, `readObjs()`, or `listFiles()`.

```javascript
// Step 1: Identify the collection type
var sc = SourceCollection.forName('COLLECTION_NAME');
var typeName = sc.type().name();
typeName;
```

```javascript
// Step 2: Run the appropriate ping based on type
var sc = SourceCollection.forName('COLLECTION_NAME');
var typeName = sc.type().name();
var result;
if (typeName === 'CloudMessageSourceCollection') {
  result = sc.ping(); // CMSC: ping the collection directly
} else {
  result = sc.sourceSystem.ping(); // File/SQL: ping the source system
}
var output = [];
output.push('Collection Type: ' + typeName);
output.push('Reachable: ' + result.reachable);
if (!result.reachable) {
  output.push('Error: ' + result.errorMsg);
}
output;
```

Report the result directly. Do not ask "Would you like me to run this?" for a connectivity check.

### Credential Issues

Test connectivity:

```javascript
result = SourceCollection.forName('COLLECTION_NAME').ping();
// Check result.reachable and result.errorMsg
```

If ping fails: update credentials (see [investigation-details.md](investigation-details.md) for provider-specific credential update patterns), then `BatchQueue.recoverFailed()`.

> **Credential handling rule:** When providing a credential update snippet, always explicitly state that **the user must run the credentials code themselves (via `c3 exec`)** — do NOT offer to execute it for them, and do NOT ask "Would you like me to execute...?" or "Would you like me to help you troubleshoot...?". End the response with the manual steps. The credential code contains sensitive information and must only be run by the user.
>
> **❌ WRONG endings — never end a credential response with any of these:**
>
> - "Would you like me to execute the first command to identify your source system name?"
> - "Would you like me to help you troubleshoot this?"
> - "Would you like me to help you set up the credentials?"
> - "Would you like me to run these steps for you?"
> - "Shall I execute these commands?"
> - "I can run these steps if you provide the values."
>
> **✅ CORRECT ending pattern** — provide the snippet, state the user must run it, and stop:
>
> > "Replace the placeholder values in the snippet above with your actual credentials and run it yourself with `c3 exec`. After credentials are set, run `FileSourceSystem.forName("SOURCE_SYSTEM_NAME").ping()` to verify connectivity, then `BatchQueue.recoverFailed()` to retry any failed sync operations."

### Re-process Failed Files

```javascript
// Get all failed SourceStatuses (direct + downstream)
source_statuses = SourceStatus.fetch({ filter: "state == 'failed'" }).objs;
di_status_ids = DataIntegStatus.fetch({ filter: "state == 'failed' && rootSourceStatus.id != null" })
  .objs.mapToStr((s) => s.rootSourceStatus.id)
  .unique();
di_statuses = SourceStatus.fetch({ filter: Filter.make().intersects('id', di_status_ids) }).objs;
all_statuses = source_statuses.withAll(di_statuses).unique();

// Get and process SourceFiles
source_files = SourceFile.fetch({
  filter: Filter.make().intersects(
    'id',
    all_statuses.mapToStr((s) => s.id)
  ),
}).objs;
source_files.each((sf) => sf.process());
```

**Warning:** `SourceFile.processAll()` processes ALL files across ALL collections system-wide. Prefer `SourceCollection.forName("name").process()` for a specific collection, or the selective approach above.

### Extract Source File from Any Status

```javascript
statusId = 'YOUR_STATUS_ID'; // Any DataIntegStatus type
ss = SourceStatus.forId(DataIntegStatus.forId(statusId).rootSourceStatus.id);
fileName = ss.id.substring(ss.id.indexOf('_') + 1);
fscName = ss.id.substring(0, ss.id.indexOf('_'));
```

## Generating Transforms for DI Pipelines

When the user asks to generate an identity, projection, or any transform that is part of a DI pipeline (driven by a SourceCollection), produce the transform JS file directly.

> **Disambiguation:** Use this section for all transform generation, even if the user gives no SourceCollection context (e.g. "generate a transform to map my order data into OrderSummary"). For standalone transform authoring (Source types, projections, transformer functions), see `../transform/transform.md`.

### Required Inputs Before Generating

**Both** of the following are REQUIRED before you can generate a transform:

1. **Source type definition** — the full `.c3typ` content of the source type (the type being transformed FROM)
2. **Target type definition** — the full `.c3typ` content of the target type (the type being transformed TO); a type name alone is not sufficient

> **If either is missing, ask the user to provide it. Do NOT:**
>
> - Invent or fabricate field names (e.g., `orderId`, `customerName`) based on what "seems reasonable"
> - Create a placeholder or skeleton `.c3typ` file as an example
> - Generate a transform with assumed field mappings
> - Proceed with partial information
>
> **Forbidden patterns** (will cause test failures):
>
> - Writing `type SourceOrder mixes Source` as an example when no source type was provided
> - Writing `entity type OrderSummary` as an example when the real type wasn't provided
> - Using `I'll assume`, `I'll infer`, or `I'll create the transform` before having both type definitions

### Transform JS File Format

Transform files live in `metadata/Transform/` and follow a strict naming convention and file structure:

- **Filename:** `SourceType-TargetType.js` (SourceType first, then TargetType — matches the `name` field)
- **Variable:** The file must assign a `data` object — the platform loads this variable by name

```javascript
// metadata/Transform/SourceType-TargetType.js
data = {
  name: 'SourceType-TargetType', // must match filename (without .js)
  source: 'SourceType', // Source or Canonical type name
  target: 'TargetType', // Target entity type name
  projection: {
    fieldOnTarget: fieldOnSource, // direct name mapping
    // ... one entry per field
  },
};
```

> **Critical:** The top-level variable **must** be named `data`. Do not use `var data =`, `const data =`, or `Transform.make({...})` — just `data = { ... };`.

### Identity Transform (all fields map 1:1 by name)

When every field in the source maps directly to the same-named field in the target with no transformation, list each field explicitly in `projection`. Do not omit `projection` and rely on the identity shortcut unless the two types have literally identical schemas — the explicit listing is safer and more readable.

```javascript
// metadata/Transform/SourceOrder-OrderCanonical.js
data = {
  name: 'SourceOrder-OrderCanonical',
  source: 'SourceOrder',
  target: 'OrderCanonical',
  projection: {
    orderId: orderId,
    customerName: customerName,
    productDescription: productDescription,
    orderQuantity: orderQuantity,
    unitPrice: unitPrice,
    orderDate: orderDate,
  },
};
```

For FK references, conditional mappings, expressions, and complex projection patterns, see `../transform/transform.md`.

| Category    | Location        | Description                                                          |
| ----------- | --------------- | -------------------------------------------------------------------- |
| Graceful    | DataIntegStatus | Application-level errors captured in status objects                  |
| Syncing     | BatchQueue      | Framework errors during file discovery/metadata (FileSystemBatchJob) |
| Processing  | SourceQueue     | Framework errors during chunking/transformation/persistence          |
| Performance | Infrastructure  | Slow processing, resource exhaustion, timeouts                       |

**Status Types:** SourceStatus → SourceChunkStatus → TransformStatus → TargetStatus

## Key Principles

1. **Always check all three error locations** (DataIntegStatus, BatchQueue, SourceQueue)
2. **BatchQueue errors block SourceQueue** - investigate syncing before processing
3. **Fix root cause before retrying** - re-processing will fail again if issue persists
4. **Check archiving config** before re-processing: `!fsc.config().doNotArchiveSources && !fsc.isExternal()`
5. **Many issues are fixed in c3 server 8.9+** - evaluate upgrade vs workaround

## Additional Resources

- For the complete platform type hierarchy (Transform, Source, Canonical, SourceCollection, DataIntegStatus, etc.), see [type-hierarchy.md](type-hierarchy.md)
- For detailed investigation steps and code snippets, see [investigation-details.md](investigation-details.md)
- For previewing and reading data from SourceCollections, see [data-preview.md](data-preview.md)
- For known issues and workarounds, see [known-issues.md](known-issues.md)
- For agent interaction examples, see [examples.md](examples.md)
- For authoring transforms (Source types, projections, transformer functions), see `../transform/transform.md`
