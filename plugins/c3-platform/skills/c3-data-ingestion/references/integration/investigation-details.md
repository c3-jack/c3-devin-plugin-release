# Data Integration Investigation Details

Detailed diagnostic steps and code snippets for C3 Data Integration troubleshooting.

## Identify Problematic SourceCollections (When Unknown)

```javascript
// Get all source types that have errors
sourceTypes = DataIntegStatus.fetch({ filter: 'firstError != null' }).objs.pluck('sourceType');

// Build a dynamic filter for those source types
filter = Filter.make();
for (var i = 0; i < sourceTypes.length; i++) {
  if (i > 0) filter = filter.or();
  filter = filter.equals('source', sourceTypes[i]);
}

// Fetch all SourceCollections matching those source types
sourceCollections = SourceCollection.fetch({ filter: filter }).objs;

output = [];
output.push('Found ' + sourceCollections.length + ' SourceCollections with errors:');
sourceCollections.forEach(function (sc) {
  output.push('- ' + sc.name + ' (Type: ' + sc.type().name() + ')');
});
output;
```

After running: report list, offer to investigate each individually, prioritize by error count.

## Graceful Error Investigation (DataIntegStatus)

### Query Failed Statuses

```javascript
failed_statuses = DataIntegStatus.fetch({ filter: 'totalErrorCount > 0' });
failed_statuses.map((s) => s.firstError);
```

Identify which status type has errors, then drill down:

- **SourceStatus** → Configuration/collection issues
- **SourceChunkStatus** → Chunking/parsing errors
- **TransformStatus** → Transformation logic errors
- **TargetStatus** → Persistence errors

### Non-Graceful Error Investigation (BatchQueue & SourceQueue)

```javascript
// BatchQueue errors (syncing phase) - filter for FileSystemBatchJob
allBatchQueueErrors = BatchQueue.errors(null, null, 100);
batchQueueErrors = allBatchQueueErrors.filter((e) => e.detail.errorMsg.includes('FileSystemBatchJob'));

// SourceQueue errors (processing phase)
sourceQueueErrors = SourceQueue.errors();

output = [];
output.push('BatchQueue errors (FileSystemBatchJob): ' + batchQueueErrors.length);
output.push('SourceQueue errors: ' + sourceQueueErrors.length);
output;
```

- BatchQueue errors: try `BatchQueue.recoverFailed()`
- SourceQueue errors: try `SourceQueue.recoverFailed()`
- Investigation priority: BatchQueue first (syncing must succeed before processing)

## Statuses Stuck in Initial State

### Detection

```javascript
initialStatuses = SourceStatus.fetch({ filter: "state == 'initial'" }).objs;

output = [];
output.push("Statuses stuck in 'initial' state: " + initialStatuses.length);
if (initialStatuses.length > 0) {
  output.push('\nFirst 10 statuses:');
  initialStatuses.slice(0, 10).forEach(function (ss, idx) {
    fileName = ss.id.substring(ss.id.indexOf('_') + 1);
    output.push(idx + 1 + '. ' + fileName);
  });
  if (initialStatuses.length > 10) {
    output.push('... and ' + (initialStatuses.length - 10) + ' more');
  }
}
output;
```

### Resolution Options

**Option 1: Process ONLY stuck files** (recommended):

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

**Option 2: Process all files in a specific collection** (confirm with user):

```javascript
SourceCollection.forName('COLLECTION_NAME').process();
```

**Option 3: Process ALL files system-wide** (requires explicit user confirmation):

```javascript
// WARNING: Processes ALL files across ALL FileSourceCollections
SourceFile.processAll();
```

This is a known behavior issue resolved in c3 server 8.9+.

## No Errors But Nothing Processing

### Check Specific FileSourceCollection Inbox

```javascript
fsc = FileSourceCollection.forName('COLLECTION_NAME');

output = [];
output.push('inboxUrl: ' + fsc.inboxUrl());
output.push('archiveUrl: ' + fsc.archiveUrl());

inboxFiles = FileSystem.listFiles(fsc.inboxUrl()).files;
output.push('Files in inbox: ' + inboxFiles.length);

if (inboxFiles.length == 0) {
  output.push('\n⚠ Inbox is empty - no files to process');
} else {
  output.push('\n✓ Files found in inbox:');
  inboxFiles.slice(0, 10).forEach(function (file, idx) {
    output.push(idx + 1 + '. ' + file.path);
  });
  if (inboxFiles.length > 10) {
    output.push('... and ' + (inboxFiles.length - 10) + ' more files');
  }
}
output;
```

### Check All FileSourceCollections

```javascript
collections = SourceCollection.fetch({ limit: -1 }).objs;
fileCollections = collections.filter((c) => c.type().name() == 'FileSourceCollection');

output = [];
fileCollections.forEach(function (fsc) {
  output.push('=== ' + fsc.name + ' ===');
  output.push('inboxUrl: ' + fsc.inboxUrl());
  inboxFiles = FileSystem.listFiles(fsc.inboxUrl()).files;
  output.push('Files in inbox: ' + inboxFiles.length);
  output.push(inboxFiles.length == 0 ? '⚠ Empty inbox' : '✓ Files ready');
  output.push('');
});
output;
```

- Empty inbox: expected when no files uploaded. Suggest adding files then triggering sync.
- Files exist but no statuses: sync hasn't been triggered.
- This check is specific to FileSourceCollections (SQL/Cloud don't have inbox URLs).

## Credential Issues

### Step 1: Test Connectivity

**Important:** `SourceCollection.ping()` is only supported for **CloudMessageSourceCollection**. For **FileSourceCollection** and **SqlSourceCollection**, call **`ping()` on the associated `SourceSystem`** (`FileSourceSystem` or `SqlSourceSystem`)—for example via `collection.sourceSystem.ping()`, or `FileSourceSystem.forName("...")` / `SqlSourceSystem.forName("...")` when you already know the system name.

**Specific collection (branch by type):**

```javascript
coll = SourceCollection.forName('COLLECTION_NAME');
result = coll.type().name() == 'CloudMessageSourceCollection' ? coll.ping() : coll.sourceSystem.ping();
output = [];
if (result.reachable) {
  output.push('✓ Ping successful - credentials working');
} else {
  output.push('✗ Ping failed: ' + result.errorMsg);
}
output;
```

**Equivalent explicit calls (when you know the collection flavor):**

- Cloud message: `CloudMessageSourceCollection.forName("COLLECTION_NAME").ping()`
- File: `FileSourceCollection.forName("COLLECTION_NAME").sourceSystem.ping()`
- SQL: `SqlSourceCollection.forName("COLLECTION_NAME").sourceSystem.ping()` or `SqlSourceSystem.forName("SOURCE_SYSTEM_NAME").ping()`

**All collections with errors:**

```javascript
sourceTypes = DataIntegStatus.fetch({ filter: 'firstError != null' }).objs.pluck('sourceType');
filter = Filter.make();
for (var i = 0; i < sourceTypes.length; i++) {
  if (i > 0) filter = filter.or();
  filter = filter.equals('source', sourceTypes[i]);
}
collections = SourceCollection.fetch({ filter: filter }).objs;

output = [];
collections.forEach(function (coll) {
  result = coll.type().name() == 'CloudMessageSourceCollection' ? coll.ping() : coll.sourceSystem.ping();
  output.push(
    (result.reachable ? '✓ ' : '✗ ') + coll.name + (result.reachable ? ' - OK' : ' - FAILED: ' + result.errorMsg)
  );
});
output;
```

### Step 2: Ensure a Source System Exists

Before setting credentials, you need a source system. If the source system is not known, prompt the user for the name. If the source system does not exist, offer to create one with a default name equal to the bucket name + `"_fss"`.

```javascript
// Check if source system exists
var fss = FileSourceSystem.forName('bucket_name_fss');

// If it doesn't exist, create and upsert one
// rootUrlOverride can come from prior context, or infer via urlFromHostAndPath
var rootUrl = FileSystem.urlFromHostAndPath('my-bucket', '');
fss = FileSourceSystem.make({ name: 'bucket_name_fss', rootUrlOverride: rootUrl }).upsert();
```

After upserting, proceed with setting credentials on the source system.

### Step 3: Update Credentials by Provider

**IMPORTANT:** When updating credentials, always provide a code snippet for the user to run themselves with `c3 exec`, rather than asking for the credentials directly. Only execute the code with credentials if the user explicitly insists.

If the source system was identified or created in Step 2, use `FileSourceSystem.forName("SOURCE_SYSTEM_NAME")` directly. Alternatively, if working from a `FileSourceCollection`, you can get the source system via `fsc.sourceSystem`.

**Azure Storage - Access Key:**

```javascript
FileSourceSystem.forName('SOURCE_SYSTEM_NAME').setCredentials(
  AzureCredentials.make({
    storageCredentials: AzureStorageCredentials.make({
      accountName: '<your-storage-account>',
      accessKey: '<your-access-key>',
    }),
  })
);
```

**Azure Storage - SAS Token:**

```javascript
FileSourceSystem.forName('SOURCE_SYSTEM_NAME').setCredentials(
  AzureCredentials.make({
    storageCredentials: AzureStorageCredentials.make({
      accountName: '<your-storage-account>',
      sasToken: '<your-sas-token>',
    }),
  })
);
```

**Azure Storage - Service Principal (8.10+ only):**

```javascript
FileSourceSystem.forName('SOURCE_SYSTEM_NAME').setCredentials(
  AzureCredentials.make({
    storageCredentials: AzureStorageCredentials.make({
      accountName: '<acct>',
      tenantId: '<tid>',
      clientId: '<cid>',
      clientSecret: '<secret>',
    }),
  })
);
```

**GCS (Google Cloud Storage):**

```javascript
FileSourceSystem.forName('SOURCE_SYSTEM_NAME').setCredentials(
  GcpCredentials.make({
    accountId: '<your-account-id>',
    clientEmail: '<sa@project.iam.gserviceaccount.com>',
    privateKey: '<-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----\n>',
    accessKey: '<your-access-key>',
  })
);
```

**AWS S3 - IAM:**

```javascript
FileSourceSystem.forName('SOURCE_SYSTEM_NAME').setCredentials(
  AwsCredentials.make({
    cloudIdentity: '<arn:aws:iam::account-id:role/role-name>',
    region: '<us-east-1>',
  })
);
```

**AWS S3 - Access Key:**

```javascript
FileSourceSystem.forName('SOURCE_SYSTEM_NAME').setCredentials(
  AwsCredentials.make({
    accessKey: '<your-access-key>',
    secretKey: '<your-secret-key>',
    region: '<us-east-1>',
  })
);
```

**SQL Source System:**

```javascript
SqlSourceSystem.forName('SYSTEM_NAME').setCredentials(
  JdbcCredentials.make({
    username: '<NEW_USERNAME>',
    password: '<NEW_PASSWORD>',
  })
);
```

**Notes:**

- Workload Identity is cluster-level, no credential updates needed in SourceCollection
- Service Principal for Azure Storage requires C3 8.10+
- Always include `region` for AWS
- GCS `privateKey` must include full PEM-formatted key with newlines

### Step 4: Retry After Credential Update

```javascript
coll = SourceCollection.forName('COLLECTION_NAME');
result = coll.type().name() == 'CloudMessageSourceCollection' ? coll.ping() : coll.sourceSystem.ping();
if (result.reachable) {
  batchRecovered = BatchQueue.recoverFailed();
  // Monitor: DataIntegStatus.fetch({filter: 'state == "computing"'})
}
```

## Extract Source File Names from DataIntegStatus

**From SourceStatus directly:**

```javascript
fileNames = SourceStatus.fetch({ filter: "state == 'failed'" }).objs.mapToStr((s) =>
  s.id.substring(s.id.indexOf('_') + 1)
);
```

**From non-SourceStatus objects (SourceChunkStatus, TransformStatus, TargetStatus):**

```javascript
statusId = 'YOUR_STATUS_ID';
ss = SourceStatus.forId(DataIntegStatus.forId(statusId).rootSourceStatus.id);
fileName = ss.id.substring(ss.id.indexOf('_') + 1);
fscName = ss.id.substring(0, ss.id.indexOf('_'));
```

**Batch extraction (all unique SourceStatuses with failures):**

```javascript
source_statuses = SourceStatus.fetch({ filter: "state == 'failed'" }).objs;
di_status_ids = DataIntegStatus.fetch({ filter: "state == 'failed' && rootSourceStatus.id != null" })
  .objs.mapToStr((s) => s.rootSourceStatus.id)
  .unique();
di_statuses = SourceStatus.fetch({ filter: Filter.make().intersects('id', di_status_ids) }).objs;
all_statuses = source_statuses.withAll(di_statuses).unique();
```

### Check File Location (Inbox vs Archive)

**With SourceStatus (preferred - auto-extracts FileSourceCollection):**

```javascript
fsc = FileSourceCollection.forName(ss.id.substring(0, ss.id.indexOf('_')));
inboxFiles = FileSystem.listFiles(fsc.inboxUrl(), -1, null, false, { globPattern: '**/' + fileName }).files;
archiveFiles = FileSystem.listFiles(fsc.archiveUrl(), -1, null, false, { globPattern: '**/' + fileName }).files;
```

**Interpretation:**

- In inbox → file hasn't been processed successfully
- In archive → file was processed (check `doNotArchiveFailedSources` config)
- In neither → file may have been deleted or moved externally
- In both → processing may have been interrupted mid-archival

## Re-process Failed Source Files

### Check Archiving First

```javascript
anySourceStatus = SourceStatus.fetch({ filter: "state == 'failed'" }).objs[0];
fscName = anySourceStatus.id.substring(0, anySourceStatus.id.indexOf('_'));
fsc = FileSourceCollection.forName(fscName);
archiving = !fsc.config().doNotArchiveSources && !fsc.isExternal();
```

If archiving enabled, files may need to be moved from archive to inbox before re-processing.

### Single File Re-process

```javascript
statusId = 'YOUR_STATUS_ID';
ss = SourceStatus.forId(DataIntegStatus.forId(statusId).rootSourceStatus.id);
sourceFile = SourceFile.fetch({ filter: Filter.make().intersects('id', [ss.id]) }).objs[0];
sourceFile.process();
```

### Batch Re-process (Failed Files Only)

```javascript
source_statuses = SourceStatus.fetch({ filter: "state == 'failed'" }).objs;
di_status_ids = DataIntegStatus.fetch({ filter: "state == 'failed' && rootSourceStatus.id != null" })
  .objs.mapToStr((s) => s.rootSourceStatus.id)
  .unique();
di_statuses = SourceStatus.fetch({ filter: Filter.make().intersects('id', di_status_ids) }).objs;
all_statuses = source_statuses.withAll(di_statuses).unique();

source_files = SourceFile.fetch({
  filter: Filter.make().intersects(
    'id',
    all_statuses.mapToStr((s) => s.id)
  ),
}).objs;
source_files.each((sf) => sf.process());
```

**Important:**

- Fix root cause first
- `SourceFile.processAll()` processes ALL files system-wide - requires explicit user confirmation
- `SourceCollection.forName("name").process()` scopes to one collection
- Monitor: check DataIntegStatus states transitioning `failed` → `computing` → `completed`

## FileSourceCollection Diagnostics

### Step 1: Basic Configuration

```javascript
fsc = FileSourceCollection.forName('COLLECTION_NAME');
output = [];
output.push('source: ' + fsc.source);
output.push('sourceSystem: ' + fsc.sourceSystem);
output.push('inboxUrl: ' + fsc.inboxUrl());
output.push('archiveUrl: ' + fsc.archiveUrl());
output;
```

### Step 2: Config Overrides

```javascript
config = FileSourceCollection.forName('COLLECTION_NAME').config();
archiving = !config.doNotArchiveSources && !fsc.isExternal();

output = [];
output.push('inboxUrlOverride: ' + config.inboxUrlOverride);
output.push('archiveUrlOverride: ' + config.archiveUrlOverride);
output.push('externalOverride: ' + config.externalOverride);
output.push('targetCollectionOverrides: ' + config.targetCollectionOverrides);
output.push('doNotChunk: ' + config.doNotChunk);
output.push('doNotArchiveStatus: ' + config.doNotArchiveStatus);
output.push('doNotArchiveSources: ' + config.doNotArchiveSources);
output.push('doNotArchiveFailedSources: ' + config.doNotArchiveFailedSources);
output.push('numErrorsToAbort: ' + config.numErrorsToAbort);
output.push('csvHeaderOverride: ' + config.csvHeaderOverride);
output.push('csvDelimiterOverride: ' + config.csvDelimiterOverride);
output.push('avroSchemaOverride: ' + config.avroSchemaOverride);
output.push('\nArchiving enabled: ' + archiving);
output;
```

### Step 3: Credential & Access Verification

Use **`FileSourceSystem.ping()`** (not `SourceCollection.ping()`—collection-level ping is only for CloudMessageSourceCollection):

```javascript
result = fsc.sourceSystem.ping();
output = [];
output.push('Reachable: ' + result.reachable);
if (!result.reachable) output.push('Error: ' + result.errorMsg);
output;
```

If reachable, test read/write access:

```javascript
FileSystem.listFiles(fsc.inboxUrl()).files[0].readString();

tmp = C3.File.make(fsc.inboxUrl() + '-tmp.txt');
tmp.writeString('Hello World!');
tmp.delete();

tmp = C3.File.make(fsc.archiveUrl() + '-tmp.txt');
tmp.writeString('Hello World!');
tmp.delete();
```

### Step 4: File Availability

```javascript
fileCount = FileSystem.countFiles(fsc.inboxUrl());
```

### Step 5: Data Format Verification (if parsing errors)

```javascript
C3.File.make("url_to_data.csv").readObjs({"serType": <your type>}).collect()
// OR
FileSystem.listFiles(fsc.inboxUrl()).files[0].readObjs({"serType": <your type>}).collect()
```

## SqlSourceCollection Diagnostics

### Step 1: Test Connectivity and Credentials

```javascript
// Ping the source system
result = SqlSourceSystem.forName('SOURCE_SYSTEM_NAME').ping();
output = ['Reachable: ' + result.reachable];
if (!result.reachable) output.push('Error: ' + result.errorMsg);
output;
```

```javascript
// Connect to verify credentials and table access
ssc = SqlSourceCollection.forName('COLLECTION_NAME');
table = ssc.connect();
```

Both ping and connect should succeed before proceeding.

### Step 2: Try Reading Objects

```javascript
SqlSourceCollection.forName('COLLECTION_NAME').readObjs().collect();
```

### Step 3: Check CDC Configuration

```javascript
config = SqlSourceSystem.forName('SOURCE_SYSTEM_NAME').config();
stageFsc = FileSourceCollection.forName(config.stageFileSourceCollectionName);

output = [];
output.push('stage: ' + config.stage);
output.push('stageFileSourceCollectionName: ' + config.stageFileSourceCollectionName);
output.push('stageFsc.doNotArchiveSources: ' + stageFsc.config().doNotArchiveSources + ' (should be true for CDC)');
output;
```

## CloudMessageSourceCollection Diagnostics

### Step 1: Test Connectivity

For this collection type, `ping()` on the **SourceCollection** (here, `CloudMessageSourceCollection`) is the supported API—unlike file/SQL collections, where you use `SourceSystem.ping()`.

```javascript
cmsc = CloudMessageSourceCollection.forName('COLLECTION_NAME');
result = cmsc.ping();
```

### Step 2: Check Registration

```javascript
cmsc.registered();
```

### Step 3: Try Reading Messages

```javascript
cmsc.readObjs().collect();
```

## SourceChunkStatus & Parsing Errors

```javascript
SourceChunkStatus.fetch({ filter: 'totalErrorCount > 0' });
```

**Performance check (slow chunking):**

```javascript
SourceCollection.forName('COLLECTION_NAME').config().chunkSizeInMb;
// Typical range: 10-50 MB
```

## TransformStatus & Transform Errors

### Query Failed Transforms

```javascript
TransformStatus.fetch({ filter: 'totalErrorCount > 0' });
```

### Verify Transform Metadata

```javascript
Transform.forName('TRANSFORM_NAME');
```

### Test Transform with Sample Data

```javascript
sources = SOURCE_COLLECTION.readObjs().first(10)
result = <SourceType>.transformSource(sources)

output = []
output.push("Successful: " + result.objs.length)
output.push("Errors: " + result.errors.length)
if (result.errors.length > 0) {
    result.errors.slice(0, 5).each(function(err, idx) {
        output.push((idx + 1) + ". " + err)
    })
}
output
```

### Check Target Collection Overrides

```javascript
config = FileSourceCollection.forName('COLLECTION_NAME').config();
config.targetCollectionOverrides;
```

## TargetStatus & Persistence Errors

### Query Failed Target Operations

```javascript
TargetStatus.fetch({ filter: 'totalErrorCount > 0' });
```

### Check DbTargetCollection Configuration

```javascript
dtc = DbTargetCollection.forName('TARGET_TYPE_NAME');
dtc.config();
dtc.config().updateMode; // "merge" or "replace"
```

Check `idempotent` flag (important for concurrent operations).

## File Archiving Issues

```javascript
fsc = FileSourceCollection.forName('COLLECTION_NAME');
config = fsc.config();

output = [];
output.push('archiveUrl: ' + fsc.archiveUrl());
output.push('archiveUrlOverride: ' + config.archiveUrlOverride);
output.push('externalOverride: ' + config.externalOverride);
output.push('doNotArchiveSources: ' + config.doNotArchiveSources);
output.push('doNotArchiveFailedSources: ' + config.doNotArchiveFailedSources);
output;

// List archived files
FileSystem.listFiles(fsc.archiveUrl());
```

## Performance Analysis

### Action Profiler (Studio > Monitor > Action Profiler)

1. Sort actions by longest execution time
2. `mergeBatch`/`upsertBatch` slow → investigate Postgres
3. `createBatch` slow → investigate Cassandra

### App Overview (Grafana > C3 App Overview)

Monitor: container restarts, CPU, memory, resource anomalies.

### Postgres (Azure Portal or Grafana > PostgreSQL Dashboard)

Key metrics: CPU, memory, disk, frequent queries, longest queries.

### Cassandra (Grafana > Cassandra Dashboard)

Key metrics: CPU, memory, disk, read/write latency.
