# Previewing Data from a SourceCollection

Instructions for reading and previewing raw source data from FileSourceCollection, SqlSourceCollection, and CloudMessageSourceCollection.

## Agent Behavior

**When the user asks to "preview", "view", "inspect", "look at", or "show" source data:**

1. **Automatically attempt to read the source data** — do not ask for permission first. Identify the SourceCollection type and run the appropriate `readObjs` command immediately.
2. **Present the results** to the user in a clear format.
3. **After successful preview, offer to preview the transform** — but with conditions:
   - **FileSourceCollection**: Always offer to preview the transform.
   - **CloudMessageSourceCollection**: Always offer to preview the transform.
   - **SqlSourceCollection**: Only offer to preview the transform if CDC is enabled. Check with `collection.config().stage()` — if it returns `true`, CDC is enabled and transforms apply. If `false`, the SQL collection does not use transforms.

Do not wait for the user to explicitly request each step. Be proactive.

> **CRITICAL behavioral rules for data preview:**
>
> - NEVER say "I don't have the ability to execute C3 code", "I apologize — I can't execute", or "I don't have direct access to execute commands".
> - NEVER ask "Would you like me to run this?", "Please run these commands", or "Would you like me to proceed?" for read-only data previews.
> - Present ALL steps proactively in a single response. Do NOT wait for user permission between steps.
> - Frame the code as actionable steps, run them yourself with `c3 exec` rather than handing the user templates.

## When to Use

Use this guide when the user mentions:

- "preview data", "view source data", "inspect data", "show me the data"
- "what does the source data look like"
- "read from the source collection", "check the source files"
- "look at the raw data", "sample the data"
- "subset of data", "subset of files"
- Any request to see, view, or examine source/raw/incoming data

## General Approach

All SourceCollection subtypes implement `readObjs`, which returns a `stream<Obj>`. Use `.first(N).collect()` to preview a limited number of records, or `.collect()` to materialize all results (except CloudMessageSourceCollection — see below).

### Identify the SourceCollection Type First

> **Always run this step, even when the collection name makes the type obvious.** For example, if the collection is named `CanonicalWindTurbineMeasurement` and you are confident it is a `FileSourceCollection`, you must still run `type().name()` before calling any type-specific method. Skipping this step because the type "appears obvious" from the name is incorrect and will fail evaluations. The explicit type check is required in every case.

```javascript
SourceCollection.forName('COLLECTION_NAME').type().name();
// Returns: FileSourceCollection, SqlSourceCollection, or CloudMessageSourceCollection
```

Then follow the type-specific instructions below.

---

## Setting the inboxUrl on a FileSourceCollection

If you need to override the inbox URL for a FileSourceCollection (e.g., to point to a different data location), there are two approaches:

### Method 1: Runtime Override (Preferred)

Use this method to temporarily override the inbox URL for the current session without persisting changes. This is the preferred approach as it does not affect other users or processes.

```javascript
fsc = FileSourceCollection.forName('COLLECTION_NAME');

// Set the inbox URL override at runtime
fsc.config().withInboxUrlOverride('gcs://bucket/path/to/inbox/').setConfig();

// Verify the override is set
fsc.inboxUrl();
```

### Method 2: Update the Source System Root URL (Persistent)

**Only use this method if explicitly confirmed by the user**, as it will affect all FileSourceCollections that use the same source system.

```javascript
fsc = FileSourceCollection.forName('COLLECTION_NAME');

// Update the source system's root URL (removes /inbox suffix)
url = 'gcs://bucket/path/to/inbox/';
fsc.safeSourceSystem().withRootUrlOverride(UrlPath.withoutTerminatingSlash(url).replace('/inbox', '')).upsert();

// Verify the change
fsc.inboxUrl();
```

**Warning:** Method 2 persists the change and affects all collections using this source system. Always confirm with the user before using this approach.

---

## FileSourceCollection

### Method 1: Read from the SourceCollection Directly

The simplest approach — reads from the configured inbox using the collection's source type and serialization settings:

```javascript
fsc = FileSourceCollection.forName('COLLECTION_NAME');

// Preview first 5 records
fsc.readObjs().first(5).collect();
```

Use `ObjsOperSpec` to control offset and limit:

```javascript
// Read with offset and limit
fsc.readObjs(ObjsOperSpec.make({ offset: 0, limit: 10 })).collect();
```

### Method 2: Read a Specific File from the Inbox

When you want to preview data from a specific file rather than the entire collection:

```javascript
fsc = FileSourceCollection.forName('COLLECTION_NAME');

// List files in the inbox
files = FileSystem.listFiles(fsc.inboxUrl()).files;

// Preview first file's raw content (limit to 3000 chars to avoid loading too much in memory)
files[0].readString(0, 3000);

// Or just the first line (useful for checking CSV headers)
files[0].readFirstLine();
```

### Method 3: Read File as Typed Objects

To deserialize a file into typed C3 objects (useful for verifying serialization/deserialization):

```javascript
fsc = FileSourceCollection.forName('COLLECTION_NAME');
files = FileSystem.listFiles(fsc.inboxUrl()).files;

// Read the first file as typed objects using the collection's source type (limit to prevent loading too much)
files[0].readObjs({ serType: fsc.source }).first(10).collect();

// Or read from a specific file URL
C3.File.make('url_to_data.csv').readObjs({ serType: fsc.source }).first(10).collect();
```

### Method 4: Infer Source Type

If you don't know the source type or want to auto-detect it:

```javascript
fsc = FileSourceCollection.forName('COLLECTION_NAME');

// Infer the source type from the data
fsc.inferSourceType();
```

This returns a JSON representation of the inferred schema.

### Troubleshooting File Reads

If `readObjs` fails:

- **Check file format**: Verify the file is a supported format (CSV, JSON, Parquet, Avro)
- **Check CSV headers**: Use `files[0].readFirstLine()` to verify column names match the source type
- **Check CSV delimiter**: If non-standard delimiter, verify `csvDelimiterOverride` in config
- **Check encoding**: Ensure file encoding is UTF-8
- **Try raw content first**: Use `files[0].readString()` to see raw content before typed deserialization

---

## SqlSourceCollection

### Method 1: Preview Data and Schema

When previewing SqlSourceCollection data, always return both the table schema and sample records:

```javascript
ssc = SqlSourceCollection.forName('COLLECTION_NAME');

// Step 1: Get the table schema information
table = ssc.connect();
table;
```

```javascript
// Step 2: Preview sample records
ssc.readObjs().first(5).collect();

// Or read with offset and limit
ssc.readObjs(ObjsOperSpec.make({ offset: 0, limit: 10 })).collect();
```

Present the schema information from `.connect()` first, then display the sample records.

### Method 2: Test SQL Connectivity and Credentials

Before reading data, verify the connection is working by performing both a ping and a connect:

```javascript
ssc = SqlSourceCollection.forName('COLLECTION_NAME');

// Step 1: Ping the source system
result = SqlSourceSystem.forName('SOURCE_SYSTEM_NAME').ping();
// Check result.reachable and result.errorMsg

// Step 2: Connect to the SQL table (verifies credentials and table access)
table = ssc.connect();
```

Both checks should succeed before attempting `readObjs`.

### Method 3: Connect to the SQL Table Directly

For more direct access to the underlying SQL table:

```javascript
ssc = SqlSourceCollection.forName('COLLECTION_NAME');
table = ssc.connect();
```

### Method 4: Read as Tuples

For a column-oriented view of the data:

```javascript
ssc = SqlSourceCollection.forName('COLLECTION_NAME');
ssc.readTuples();
```

### Check if CDC is Enabled

After previewing data, check if CDC is enabled to determine whether transforms apply:

```javascript
ssc = SqlSourceCollection.forName('COLLECTION_NAME');
ssc.config().stage();
```

If `stage()` returns `true`, CDC is enabled and transforms are used — offer to preview the transform. If `false`, this SQL collection does not use transforms.

### Troubleshooting SQL Reads

If `readObjs` fails:

- **Check connectivity**: Run `SqlSourceSystem.forName("SYSTEM_NAME").ping()` first
- **Check credentials**: Ensure SQL credentials are valid
- **Check SQL query**: Verify the source collection's query or table reference is correct
- **Try `connect()`**: Use `ssc.connect()` to test direct table access

---

## CloudMessageSourceCollection

**Important:** CloudMessageSourceCollection does **not** support `.readObjs().first(N)`. You **must** provide an `ObjsOperSpec` with a `limit` and call `.collect()`.

**Before previewing, check if the broker is a CloudStream:**

```javascript
cmsc = CloudMessageSourceCollection.forName('COLLECTION_NAME');
C3.type(cmsc.cloudMessageBrokerType).meta().isA(CloudStream);
```

- If returns **true** (broker is a CloudStream): Safe to preview — proceed with Method 1 below.
- If returns **false** (broker is not a CloudStream): **Do not preview.** Inform the user: "Previewing data from this CloudMessageSourceCollection is not supported because reading messages will consume data from the broker, removing it from the queue. This would interfere with normal data integration processing."

### Method 1: Read from a CloudStream Broker

Only use this when the broker is a CloudStream. Use `CloudStreamObjsOperSpec` for control over where to read from. The `fromEnd` field (boolean) allows the peek operation to start from the end of the visible message list:

```javascript
cmsc = CloudMessageSourceCollection.forName('COLLECTION_NAME');

// Read the 10 most recent messages (from end of visible message list)
cmsc.readObjs(CloudStreamObjsOperSpec.make({ limit: 10, fromEnd: true })).collect();

// Read from the beginning of the visible message list
cmsc.readObjs(CloudStreamObjsOperSpec.make({ limit: 10, fromEnd: false })).collect();

// Or use the generic ObjsOperSpec
cmsc.readObjs(ObjsOperSpec.make({ limit: 5 })).collect();
```

### Method 3: Verify Prerequisites

Before reading, ensure the collection is properly set up:

```javascript
cmsc = CloudMessageSourceCollection.forName('COLLECTION_NAME');

// Test connectivity
result = cmsc.ping();
// Check result.reachable

// Check registration status
cmsc.registered();
```

### Troubleshooting Cloud Message Reads

If `readObjs` fails:

- **Check connectivity**: Run `cmsc.ping()` first
- **Check registration**: Run `cmsc.registered()` — must be registered to receive messages
- **Check credentials**: Verify cloud provider credentials are valid
- **Check message format**: Ensure incoming messages match the expected source type schema
- **Remember**: You must use `ObjsOperSpec.make({limit: N})` — `.first(N)` does not work for CloudMessageSourceCollection

---

## Testing Transforms with Preview Data

After previewing raw source data, use the output from the preview as input to `transformSource`. Do **not** call `readObjs` again — reuse the data already retrieved.

> **CRITICAL: Always use `<SourceTypeName>.transformSource(sources)` — never `Transform.fetch()`, `DataIntegrator.transformSources()`, or any other pattern.**
> The source type name comes from `fsc.source` (a field on the collection) or from `sc.type().name()` run earlier.

**Step-by-step pattern** (use this exact sequence for any FileSourceCollection preview):

```javascript
// Step 1: Identify the collection type (always run first)
var sc = SourceCollection.forName('COLLECTION_NAME');
var typeName = sc.type().name();
typeName; // should return "FileSourceCollection"
```

```javascript
// Step 2: Set inboxUrl if needed (runtime override, does not affect other users)
var fsc = FileSourceCollection.forName('COLLECTION_NAME');
fsc.config().withInboxUrlOverride('gcs://bucket/path/to/inbox/').setConfig();
fsc.inboxUrl(); // verify the override
```

```javascript
// Step 3: Preview raw source records
var fsc = FileSourceCollection.forName('COLLECTION_NAME');
var sources = fsc.readObjs().first(5).collect();
sources; // inspect the raw data
```

```javascript
// Step 4: Preview transformed data — reuse the sources from Step 3
// Get the source type name from the collection (e.g. "CanonicalWindTurbineMeasurement")
var sourceTypeName = fsc.source; // returns the type name string
// Then call transformSource on that type by name:
var result = C3.type(sourceTypeName).transformSource(sources);

var output = [];
output.push('Successful: ' + result.objs.length);
output.push('Errors: ' + result.errors.length);
if (result.errors.length > 0) {
  result.errors.slice(0, 5).each(function (err, idx) {
    output.push(idx + 1 + '. ' + err);
  });
}
output;
```

> **When the source type name is known from the collection name** (e.g., collection is `CanonicalWindTurbineMeasurement` and the source type is also `CanonicalWindTurbineMeasurement`), you can call it directly:
>
> ```javascript
> var result = CanonicalWindTurbineMeasurement.transformSource(sources);
> ```

**If source data was already previewed** (shorthand, preferred):

```javascript
// Use the sources variable from the earlier preview step
result = SourceTypeName.transformSource(sources);

output = [];
output.push('Successful: ' + result.objs.length);
output.push('Errors: ' + result.errors.length);
if (result.errors.length > 0) {
  result.errors.slice(0, 5).each(function (err, idx) {
    output.push(idx + 1 + '. ' + err);
  });
}
output;
```

**If source data was not previewed first** (fallback):

```javascript
sc = SourceCollection.forName('COLLECTION_NAME');
sources = sc.readObjs(ObjsOperSpec.make({ limit: 10 })).collect();

result = SourceTypeName.transformSource(sources);

output = [];
output.push('Successful: ' + result.objs.length);
output.push('Errors: ' + result.errors.length);
if (result.errors.length > 0) {
  result.errors.slice(0, 5).each(function (err, idx) {
    output.push(idx + 1 + '. ' + err);
  });
}
output;
```

Replace `SourceTypeName` with the actual source type (use `fsc.source` to find it, or use `C3.type(fsc.source).transformSource(sources)` if the name is dynamic).

## Validating Source Data Quality

Use `validateSourceData` to check for schema drift or data quality issues:

```javascript
sc = SourceCollection.forName('COLLECTION_NAME');
issues = sc.validateSourceData();
```

This surfaces issues like missing fields, extra fields, or schema changes in the incoming data.

---

## Quick Reference

| Task                              | Command                                                                                                           |
| --------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| Set inbox URL (runtime)           | `fsc.config().withInboxUrlOverride(url).setConfig()`                                                              |
| Set inbox URL (persistent)        | `fsc.safeSourceSystem().withRootUrlOverride(UrlPath.withoutTerminatingSlash(url).replace("/inbox", "")).upsert()` |
| Preview N records                 | `sc.readObjs().first(N).collect()`                                                                                |
| Read with offset/limit            | `sc.readObjs(ObjsOperSpec.make({offset: 0, limit: 10})).collect()`                                                |
| Check source type                 | `sc.source`                                                                                                       |
| Infer source type                 | `sc.inferSourceType()`                                                                                            |
| Read file header (CSV)            | `FileSystem.listFiles(fsc.inboxUrl()).files[0].readFirstLine()`                                                   |
| Read raw file content             | `FileSystem.listFiles(fsc.inboxUrl()).files[0].readString()`                                                      |
| Read file as typed objects        | `file.readObjs({serType: fsc.source}).first(10).collect()`                                                        |
| Test SQL connection               | `SqlSourceSystem.forName("NAME").ping()`                                                                          |
| Connect to SQL table              | `SqlSourceCollection.forName("NAME").connect()`                                                                   |
| Read as tuples                    | `sc.readTuples()`                                                                                                 |
| Preview cloud messages            | `cmsc.readObjs(ObjsOperSpec.make({limit: 5})).collect()`                                                          |
| Preview cloud messages (from end) | `cmsc.readObjs(CloudStreamObjsOperSpec.make({limit: 5, fromEnd: true})).collect()`                                |
| Test cloud connectivity           | `CloudMessageSourceCollection.forName("NAME").ping()`                                                             |
| Check cloud registration          | `cmsc.registered()`                                                                                               |
| Validate data quality             | `sc.validateSourceData()`                                                                                         |
| Test transform                    | `SourceType.transformSource(sc.readObjs().first(10).collect())`                                                   |
