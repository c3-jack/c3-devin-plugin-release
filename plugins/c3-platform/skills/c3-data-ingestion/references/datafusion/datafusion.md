# C3 AI Data Fusion Instructions

**TRIGGER KEYWORDS**: Snowflake, PostgreSQL, MySQL, SQL Server, Redshift, Databricks, database connection, external data, data source, JDBC, SqlSourceSystem, FileSourceSystem, CSV upload, data integration, connect to database, external type, HubSpot, Jira, Salesforce, syncToDataLake, Data Lake, DataInteg.Pipeline, partition expressions, pauseSyncToDataLake

These instructions guide the integration and usage of external data sources in C3 AI applications. **READ THIS FILE WHEN**:

- User asks to connect to any database (Snowflake, PostgreSQL, MySQL, etc.)
- User mentions external data sources or data integration
- User wants to upload CSV/JSON files
- User references SqlSourceSystem, FileSourceSystem, or JDBC
- User asks about external types or Data Fusion
- User wants to sync data to Data Lake (`syncToDataLake`)
- User asks about Data Lake pipelines or periodic data synchronization

**⚠️ For CRUD operations, filtering, and pagination, see the `c3-crud` skill**

## Overview

Data Fusion enables seamless integration with external systems through the C3 AI platform. The typical workflow involves:

1. **Configure the connection** using the Data Fusion UI in AI Studio OR programmatically via SqlSourceSystem API
2. **Use the generated external types** in your application code
3. **Update application logic** to use the external data source instead of synthetic/seed data
4. **(Optional) Sync to Data Lake** for persistent storage and Spark SQL querying via `syncToDataLake`

---

## Setting Up SQL Database Connections

Connect to external databases and explore schemas programmatically—no UI needed.

### Required Fields by Database

When a user asks to connect without providing all details, **prompt for missing required fields**.

| Database       | Required                                                 | Optional                     | Notes                                 |
| -------------- | -------------------------------------------------------- | ---------------------------- | ------------------------------------- |
| **Snowflake**  | account, warehouse, database, schema, username, password | role                         | warehouse goes in `properties`        |
| **PostgreSQL** | host, database, username, password                       | port (5432), schema (public) |                                       |
| **MySQL**      | host, database, username, password                       | port (3306)                  | schema must be `""`                   |
| **SQL Server** | host, database, username, password                       | port (1433), schema (dbo)    |                                       |
| **Redshift**   | host, database, username, password                       | port (5439), schema (public) |                                       |
| **Databricks** | host, httpPath, catalog, schema, token                   |                              | username=`"token"`, token as password |
| **Oracle**     | host, serviceName, username, password                    | port (1521), schema          |                                       |

### Quick Start: Connect to a SQL Database

⚠️ **IMPORTANT: Credential Setup Must Be Done Manually**

The agent **MUST NOT** execute credential setup code via `c3 exec`. Credentials contain sensitive information and should only be run by the user directly.

#### Step 1: User Runs Credential Setup (Manual)

**Generate the appropriate code using values from the table above. User runs in Static Console/Jupyter.**

```python
source = c3.SqlSourceSystem.forName("my_source")
if not source:
    source = c3.SqlSourceSystem.make({"name": "my_source"}).upsert()

creds = c3.JdbcCredentials.fromServerEndpoint(
    "HOST_OR_ACCOUNT",            # host (or account for Snowflake)
    -1,                            # port (-1 for default)
    c3.DatastoreType.POSTGRES,     # SNOWFLAKE, MYSQL, MSSQL, REDSHIFT, DATABRICKS
    "DATABASE",
    "SCHEMA",                      # use "" for MySQL
    "USERNAME",
    "PASSWORD"
)
# Snowflake: creds = creds.withField("properties", {"warehouse": "WH"})
# Databricks: creds = creds.withField("properties", {"httpPath": "/sql/..."})
source.setCredentials(creds, False)

result = source.ping()
print("Connected!" if result.reachable else f"Failed: {result.errorMsg}")
```

#### Step 2: User Confirms Source System Name

After the user runs the setup, **ask them to confirm**:

1. The `SqlSourceSystem` name they used (e.g., `"my_source"`)
2. Whether the `ping()` was successful

#### Step 3: Agent Can Now Explore the Database

Once the user confirms the source system name and successful connection, the agent can use `c3 exec --py` to explore tables and columns:

```python
source = c3.SqlSourceSystem.forName("my_source")  # Use the name provided by user
result = source.ping()
"Connected!" if result.reachable else f"Failed: {result.errorMsg}"
```

### Explore Tables & Columns

⚠️ **Only run this after the user has confirmed their SqlSourceSystem name and successful connection.**

```python
# Replace "my_source" with the actual source system name provided by the user
source = c3.SqlSourceSystem.forName("my_source")
jdbc = source.connect()

results = []

# List all tables
res = jdbc.listTableNames(c3.JdbcListTableNamesSpec.make({"limit": 100}))
for name in res.names or []:
    results.append(f"  - {name}")

# Describe a specific table
table = jdbc.table("CUSTOMERS", True)  # failIfMissing=True
results.append(f"\nTable: {table.name}")
for col in table.columns or []:
    results.append(f"  {col.name}: {col.vendorDataType or col.dataType}")

'\n'.join(results)
```

### Supported Database Types

| Database   | DatastoreType | Notes                           |
| ---------- | ------------- | ------------------------------- |
| Snowflake  | `SNOWFLAKE`   | Add `warehouse` to properties   |
| PostgreSQL | `POSTGRES`    |                                 |
| MySQL      | `MYSQL`       | Use empty string for schemaName |
| SQL Server | `MSSQL`       |                                 |
| Redshift   | `REDSHIFT`    |                                 |
| Databricks | `DATABRICKS`  |                                 |

### Connection Troubleshooting

| Error                 | Fix                                                    |
| --------------------- | ------------------------------------------------------ |
| "Connection failed"   | Check server endpoint, credentials, and network access |
| "No active warehouse" | Add `warehouse` to properties (Snowflake)              |
| "Table not found"     | Check exact name with `listTableNames()` first         |

### Managing Source Systems

```python
# List all configured source systems
result = c3.SqlSourceSystem.fetch({"limit": 100, "include": "id, name"})
[{"id": s.id, "name": s.name} for s in result.objs or []]
```

### Describe Table with Full Details

```python
source = c3.SqlSourceSystem.forName("my_source")
jdbc = source.connect()

# Get table with schema and column details
table = jdbc.table("CUSTOMERS", True)  # failIfMissing=True
columns = []
for col in table.columns or []:
    dtype = col.vendorDataType or col.dataType
    columns.append({
        "name": col.name,
        "type": dtype,
        "length": col.length if col.length else None
    })

{"table": table.name, "schema": table.schema or "N/A", "columns": columns}
```

### Preview Table Data

After connecting, you can preview actual data from tables:

```python
source = c3.SqlSourceSystem.forName("my_source")

# Method 1: Using SqlSourceSystem.previewTable (recommended for quick previews)
preview = source.previewTable("CUSTOMERS", 10)  # limit=10 rows (default is 20)

# Access column information
columns = [{"name": col.name, "type": col.vendorDataType or str(col.dataType)} for col in preview.columns]

# Access row data - first CellTuple contains column names, rest are data rows
rows = []
for cell_tuple in preview.cells:
    row = [cell.value for cell in cell_tuple.cells]
    rows.append(row)

{"columns": columns, "rows": rows}
```

## File-Based Data Sources (CSV, JSON, etc.)

Upload files to C3 using FileSourceSystem and FileSourceCollection.

⚠️ **Execute all code with `c3 exec --py -s $C3_SNE_URL/<app> -t $C3_AUTH_TOKEN '<code>'`. Do NOT just show code—run it.**

### Complete File Upload Workflow

**Agent MUST execute these steps automatically after user provides the files:**

#### Step 1: Upload File(s)

```python
SYSTEM_NAME = "MyDataSystem"
COLLECTION_NAME = "MyCollection"
FILE_NAME = "data.csv"


source_system = c3.FileSourceSystem(name=SYSTEM_NAME).upsert()
fsc = c3.FileSourceCollection(name=COLLECTION_NAME, sourceSystem=source_system).upsert()
```

Briefly analyze the schema of the files (do not read the entire file), if they have different schemas put them in different source collections.

Upload the files attached by the user to the file source collection's inbox URL (`fsc.inboxUrl()`).

#### Step 2: Infer Schema

```python
fsc = c3.FileSourceCollection.fetch({
    "filter": "name == 'MyCollection'",
    "include": "this, sourceSystem",
    "limit": 1
}).objs[0]
fsc.inferSourceType()
```

#### Step 3: Create Source Type File

Based on inferred schema, create `src/source/SourceMyEntity.c3typ` following the transform guidance in `references/transform/transform.md`:

```c3typ
type SourceMyEntity mixes Source {
  id: string
  name: string
  value: double
}
```

#### Step 4: Link Source Type

```python
c3.FileSourceCollection(name="MyCollection", source="SourceMyEntity").upsert()
```

#### Step 5: Choose Your Path

At this point, choose **one** of the following based on your goal:

- **Data Lake sync** (Iceberg table queryable via Spark SQL) → **Skip Step 6 below** and go directly to [Syncing to Data Lake](#syncing-to-data-lake). Do **NOT** call `SourceFile.syncAll()` or `fsc.process()` — these archive files out of the inbox, causing the Data Lake LOAD step to fail with `"input source files is empty"`.
- **Standard DI processing** (persist to C3 entity store) → Continue to Step 6 below.

#### Step 6: Sync and Process (Standard DI Only)

⚠️ **Skip this step if you plan to sync to Data Lake.** Calling `syncAll` or `process()` archives files from the inbox, which the Data Lake LOAD step needs.

```python
fsc = c3.FileSourceCollection.fetch({
    "filter": "name == 'MyCollection'",
    "include": "this, sourceSystem",
    "limit": 1
}).objs[0]
c3.SourceFile.syncAll(fsc.inboxUrl(), {"process": False})
```

#### Step 7: Verify (Optional)

```python
# Check SourceFiles were created
source_files = c3.SourceFile.fetch({
    "filter": "sourceCollectionName == 'MyCollection'",
    "include": "id, url, status",
    "limit": 10
}).objs
[{"url": sf.url, "status": sf.status} for sf in source_files]
```

---

### Multiple Files (Different Schemas)

Create separate file source collections per schema - one collection per unique schema structure. Repeat the full workflow for each.

---

### API Quick Reference

| Operation                               | Code                                                                                                            |
| --------------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| Create system                           | `c3.FileSourceSystem(name="X").upsert()`                                                                        |
| Create collection                       | `c3.FileSourceCollection(name="X", sourceSystem=source_system).upsert()`                                        |
| Get collection                          | `c3.FileSourceCollection.fetch({"filter": "name == 'X'", "include": "this, sourceSystem", "limit": 1}).objs[0]` |
| Get inbox URL                           | `fsc.inboxUrl()`                                                                                                |
| List files                              | `c3.FileSystem.listFiles(url).files`                                                                            |
| Count files                             | `c3.FileSystem.countFiles(url)`                                                                                 |
| Infer schema                            | `fsc.inferSourceType()`                                                                                         |
| Link source type                        | `c3.FileSourceCollection(name="X", source="SourceType").upsert()`                                               |
| Sync files (⚠️ skip if using Data Lake) | `c3.SourceFile.syncAll(fsc.inboxUrl(), {"process": False})`                                                     |

### Troubleshooting

| Issue                      | Fix                                                |
| -------------------------- | -------------------------------------------------- |
| `syncAll` fails with null  | Source type required—link source type first        |
| Files not in `listFiles()` | Verify `fsc.inboxUrl()` path is correct            |
| Schema mismatch            | Use `fsc.inferSourceType()` to check actual schema |

---

## Syncing to Data Lake

Persist file data as queryable Iceberg tables. Supports CSV, Parquet, JSON, Avro, ORC.

`syncToDataLake` creates a **DataInteg.Pipeline** (SYNC + LOAD steps) and a daily **CronJob**.

### ⚠️ Critical Rules

1. **Step ordering**: Upload → Link source → `syncToDataLake` → `executePipeline` → verify. **NEVER** call `SourceFile.syncAll()`, `fsc.process()`, or any other processing/sync call before `executePipeline` — these operations **archive** files out of the inbox, causing the LOAD step to fail with `"input source files is empty"`. The pipeline's own SYNC step handles file discovery.
2. **Must manually execute pipeline**: The CronJob runs at midnight. Without calling `executePipeline`, the table will have schema but **zero rows**.
3. **Pair return type**: `syncToDataLake` returns a `Pair`. Accessors are `.fst` (pipeline) and `.snd` (cronJob) — NOT `.first`/`.second`.
4. **Spark SQL table names**: Spark cannot resolve logical names like `SourceMyData`. You must use the internal UUID table name: `catalog.table('SourceMyData').tableName`, then query with backtick quoting.
5. **Partitions**: Must be specified on the **first** `syncToDataLake` call. Cannot be changed later without deleting the pipeline and table.

### Workflow

**Prerequisites** — complete Steps 1–4 of "File-Based Data Sources" above (create FileSourceSystem, FileSourceCollection, upload file, create Source type per `references/transform/transform.md`, and link source type). **STOP at Step 5 and choose the Data Lake path** — do NOT run Step 6 (`syncAll`/`process`). The file **must still be in the inbox** when you run the steps below.

```python
# 1. Create pipeline + CronJob
fsc = c3.FileSourceCollection.forName("MyCollection")
c3.DataInteg.Pipeline.syncToDataLake(fsc)
# With partitions: c3.DataInteg.Pipeline.syncToDataLake(fsc, ["date", "region"])

# 2. ⚠️ IMMEDIATELY execute pipeline (SYNC discovers files, LOAD writes to table)
executor = c3.DataInteg.Executor.fetch({"include": "id, pipeline", "limit": 1}).objs[0]
executor.executePipeline(c3.DataInteg.Executor.Spec(synchronous=True))

# 3. Verify data loaded
catalog = c3.DataLake.Catalog.inst()
internal_name = catalog.table("SourceMyData").tableName

ss = c3.SparkCluster.dataSparkSession()
df = ss.sql(f"SELECT * FROM datasets.dfl.`{internal_name}`")
df.count()   # Per-column non-null counts — all should match expected row count
df.head(5)   # Preview rows
```

### Pause / Resume

```python
# Pause
c3.DataInteg.Pipeline.pauseSyncToDataLake(c3.FileSourceCollection.forName("X"))

# Resume (just call syncToDataLake again)
c3.DataInteg.Pipeline.syncToDataLake(c3.FileSourceCollection.forName("X"))
```

### Monitor Sync Status

```python
fsc = c3.FileSourceCollection.forName("MyCollection")

# Pipeline status
pipelines = c3.DataInteg.Pipeline.fetch({
    "filter": c3.Filter.eq("source.id", fsc.id),
    "include": "id, source, steps, kind",
    "limit": 10
}).objs

# Executor execution results (check _results for per-step status)
executor = c3.DataInteg.Executor.fetch({"include": "this", "limit": 1}).objs[0]
# executor._status  → overall status (started, completed, etc.)
# executor._results → per-step results with status and errorMessage

# Source file statuses
statuses = c3.SourceStatus.fetch({"include": "id, state, firstError", "limit": 20}).objs
```

### Query Data Lake Tables After Sync

Spark SQL cannot resolve logical Source type names directly. Always resolve the internal UUID table name first.

```python
catalog = c3.DataLake.Catalog.inst()

# List all Data Lake tables
tables = catalog.tables()
for t in tables:
    print(f"{t.namespace}.{t.name}")

# Resolve internal table name (required for Spark SQL)
table = catalog.table("SourceMyData")
table_name = table.tableName

# Query using internal name with backtick quoting
ss = c3.SparkCluster.dataSparkSession()
df = ss.sql(f"SELECT * FROM datasets.dfl.`{table_name}` LIMIT 100")
df.count()   # Per-column non-null counts
df.head(10)  # Preview rows
```

### API Quick Reference

| Operation               | Code                                                                     |
| ----------------------- | ------------------------------------------------------------------------ |
| Sync to Data Lake       | `c3.DataInteg.Pipeline.syncToDataLake(fsc)`                              |
| Sync with partitions    | `c3.DataInteg.Pipeline.syncToDataLake(fsc, ["col1", "col2"])`            |
| Execute pipeline now    | `executor.executePipeline(c3.DataInteg.Executor.Spec(synchronous=True))` |
| Pause sync              | `c3.DataInteg.Pipeline.pauseSyncToDataLake(fsc)`                         |
| Get internal table name | `c3.DataLake.Catalog.inst().table("SourceType").tableName`               |
| Query table             | ``ss.sql(f"SELECT * FROM datasets.dfl.`{internal_name}`")``              |
| Verify row count        | `df.count()`                                                             |
| Preview rows            | `df.head(N)`                                                             |

### Troubleshooting

| Issue                               | Cause                                                                                               | Fix                                                                                  |
| ----------------------------------- | --------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------ |
| Table has schema but 0 rows         | `executePipeline` was never called                                                                  | Fetch executor and call `executePipeline` with `synchronous=True`                    |
| LOAD: "input source files is empty" | `SourceFile.syncAll()` or `process()` called before `executePipeline`, archiving files out of inbox | Re-upload file, then run `executePipeline` BEFORE any `syncAll`/`process` calls      |
| SourceStatus stuck in "initial"     | File discovered but never processed/loaded                                                          | Run `executePipeline` (Data Lake) or `fsc.process()` (DI)                            |
| Spark: TABLE_OR_VIEW_NOT_FOUND      | Using logical name instead of internal UUID                                                         | Use `catalog.table('Name').tableName` with backtick quoting                          |
| Pair accessor error in Python       | `.first`/`.second` don't exist                                                                      | Use `.fst`/`.snd` — or just ignore the return and fetch executor separately          |
| Executor already exists             | Calling `make()` when one exists                                                                    | Fetch existing: `c3.DataInteg.Executor.fetch({"include": "id", "limit": 1}).objs[0]` |
| Partitions not applied              | Called `syncToDataLake` without partitions first                                                    | Delete pipeline + table, re-create with partitions on first call                     |

### Nuclear Reset (Start Fresh)

```python
# Remove pipeline infrastructure
def tryRemove(fn):
    try:
        fn()
    except Exception as e:
        C3.logger("DataFusionReset").error("Remove failed: {}", e)

for e in c3.DataInteg.Executor.fetch({"limit": 10}).objs:
    tryRemove(e.remove)

tryRemove(c3.DataInteg.Pipeline.forId("<COLLECTION>_defaultDataLakePipeline").get("this").remove)

# Remove Data Lake table
tryRemove(c3.DataLake.Catalog.inst().table("SourceTypeName").remove)

# Clean up statuses (repeat per type until fetch returns nothing)
for t in (c3.SourceFile, c3.SourceStatus, c3.DataIntegStatus):
    for s in t.fetch({"limit": 50}).objs:
        tryRemove(s.remove)

# Now re-upload file and run complete workflow from scratch
```

---

## Finding External Data Sources

When a user asks you to integrate or use an external data source:

1. **Locate the external type definition** under the `src/external/` folder
2. **Identify the relevant type** that corresponds to the external system (e.g., `HubspotTicket`, `JiraIssue`, `SnowflakeData`)
3. **Review the type structure** to understand available fields, data types, and relationships

```
# Example structure
src/
  external/
    HubspotHubSpotV3Tickets.c3typ    # External system collection type
    JiraIssues.c3typ                  # External Jira data
    SnowflakeCustomers.c3typ          # External Snowflake table
```

## Integration Patterns

### 1. Direct Use of External Types

The primary pattern is to **use external types directly** in your application without creating intermediate types or transformations.

#### Backend API Implementation

Defaults belong in the `.c3typ` declaration, not the implementation (syntax UNVERIFIED on a live SNE):

```c3typ
getTickets: function(limit: int = 50, offset: int = 0): [HubspotHubSpotV3Tickets] py
getOpenTickets: function(status: string = "OPEN"): [HubspotHubSpotV3Tickets] py
```

```python
# CORRECT: Query external type directly
def getTickets(cls, limit, offset):
    return c3.HubspotHubSpotV3Tickets.fetch({
        "limit": limit,
        "offset": offset,
        "include": "this",
        "order": "descending(hs_createdate)"
    }).objs

# CORRECT: Filter external data
def getOpenTickets(cls, status):
    return c3.HubspotHubSpotV3Tickets.fetch({
        "include": "this",
        "filter": c3.Filter.eq("hs_ticket_status", status)
    }).objs

# CORRECT: Get single external record
def getTicketById(cls, ticketId):
    return c3.HubspotHubSpotV3Tickets.forId(ticketId).get("this")
```

#### Frontend Integration

```typescript
// CORRECT: Never interpolate user input into a filter string. Pass it as an
// argument to a backend method that builds the filter with Filter.eq.
const fetchOpenTickets = async (status: string) => {
  return await c3Action('HubspotHubSpotV3Tickets', 'getOpenTickets', [status]);
};

// CORRECT: Get single external record through the backend method
const getTicket = async (ticketId: string) => {
  return await c3Action('HubspotHubSpotV3Tickets', 'getTicketById', [ticketId]);
};

// CORRECT: Paginated fetch with no filter
const fetchTickets = async (limit: number, offset: number) => {
  const response = await c3Action('HubspotHubSpotV3Tickets', 'fetch', {
    limit,
    offset,
    include: 'this',
  });
  return { objs: response.objs, count: response.count };
};
```

### 2. Updating Existing Code

When migrating from synthetic/seed data to external data sources:

#### Step 1: Identify All Data Touch Points

Review all files that reference the old type:

- **Backend implementations** (`.py`, `.js` files)
- **Frontend components** (`.tsx`, `.ts` files)
- **Type definitions** (`.c3typ` files)
- **Seed data** (`.json` files)

#### Step 2: Update Backend Logic

```python
# BEFORE: Using synthetic data type
def getAllOrders(cls):
    return c3.Order.fetch({"limit": -1, "include": "this"}).objs

# AFTER: Using external data source
def getAllOrders(cls):
    return c3.SalesforceOrders.fetch({
        "limit": -1,
        "include": "this"
    }).objs
```

#### Step 3: Update Frontend References

```typescript
# BEFORE: Using synthetic data interface
interface Order {
  id: string;
  status: 'Pending' | 'Shipped' | 'Delivered';  // Assumed enum
  customerName: string;
}

# AFTER: Using external data structure
interface SalesforceOrder {
  id: string;
  Status__c: string;  // Actual Salesforce field
  Account_Name__c: string;  // Actual field name from external system
  # Add all actual fields from external source
}

# Update API calls
const orders = await c3Action('SalesforceOrders', 'fetch', { limit: 50, offset: 0 });
```

#### Step 4: Review Data Format Assumptions

⚠️ **CRITICAL**: Revisit all assumptions made based on synthetic data:

- **Enum values**: External data may have different status values than your test data
- **Field names**: External systems often use different naming conventions (e.g., `snake_case`, `PascalCase`, custom prefixes)
- **Data types**: Dates, numbers, and booleans may be formatted differently
- **Null handling**: External data may have more null/missing values
- **Relationships**: External systems may structure relationships differently

```python
# BEFORE: Assumed enum based on seed data
if order.status == "Pending":
    # ...

# AFTER: Check actual external values
# Review external type definition first!
if order.Status__c == "NEW" or order.Status__c == "OPEN":
    # Use actual status values from external system
```

## Data Fetching with External Sources

### Always Use Pagination

⚠️ **Never fetch all external data at once**. Always use pagination with `limit` and `offset`.

**See the `c3-crud` skill for complete pagination and filtering patterns.**

```python
# CORRECT: Paginated fetching of external data (limit/offset defaults declared in the .c3typ)
def getTickets(cls, limit, offset):
    return c3.HubspotHubSpotV3Tickets.fetch({
        "limit": limit,
        "offset": offset,
        "include": "this",
        "order": "descending(hs_createdate)"
    })
```

```javascript
// CORRECT: Paginated fetching of external data
function getTickets(limit, offset) {
  return HubspotHubSpotV3Tickets.fetch({
    limit: limit,
    offset: offset,
    include: 'this',
    order: 'descending(hs_createdate)',
  });
}
```

### Apply Filters for External Data

**See the `c3-crud` skill for complete Filter API reference.**

```python
# Python: Filter external data
def getFilteredTickets(cls, startDate, endDate, status):
    filter_obj = c3.Filter.ge("hs_createdate", startDate).and_(
        c3.Filter.le("hs_createdate", endDate)
    )
    if status:
        filter_obj = filter_obj.and_(c3.Filter.eq("hs_ticket_status", status))

    return c3.HubspotHubSpotV3Tickets.fetch({
        "limit": 100,
        "offset": 0,
        "include": "this",
        "filter": filter_obj
    }).objs
```

```javascript
// JavaScript: Filter external data
function getFilteredTickets(startDate, endDate, status) {
  var filter = Filter.ge('hs_createdate', startDate).and().le('hs_createdate', endDate);

  if (status) {
    filter = filter.and().eq('hs_ticket_status', status);
  }

  return HubspotHubSpotV3Tickets.fetch({
    limit: 100,
    offset: 0,
    include: 'this',
    filter: filter,
  }).objs;
}
```

## Common Integration Scenarios

### Scenario 1: Replacing Synthetic Types

When you've built features using synthetic data and now have an external source:

1. **Keep the interface consistent** in your frontend (if possible)
2. **Update backend methods** to query external types
3. **Map field names** if external schema differs
4. **Update TypeScript interfaces** to match external data structure

```python
# Wrapper method to maintain API consistency
# limit/offset defaults are declared in the .c3typ; buildFilter is a declared
# type method (filters: map<string, string>) returning a Filter built with Filter.eq
def getTickets(cls, limit, offset, filters):
    fetch_spec = {
        "limit": limit,
        "offset": offset,
        "include": "this"
    }

    if filters:
        fetch_spec["filter"] = cls.buildFilter(filters)

    return c3.HubspotHubSpotV3Tickets.fetch(fetch_spec).objs
```

### Scenario 2: Joining External with Internal Data

When combining external data with internal C3 types:

```python
def enrichTicketWithInternalData(cls, ticketId):
    # Fetch from external source
    external_ticket = c3.HubspotHubSpotV3Tickets.forId(ticketId).get("this")

    # Enrich with internal data
    internal_user = c3.User.fetch({
        "filter": c3.Filter.eq("email", external_ticket.hs_contact_email),
        "limit": 1
    }).objs

    return {
        "ticket": external_ticket,
        "user": internal_user[0] if internal_user else None
    }
```

### Scenario 3: Caching External Data

For frequently accessed external data, consider caching:

```python
def syncExternalDataToCache(cls, pageSize):
    """
    Sync external data to an internal cache type. Idempotent: the cache id is
    the external id, so a re-run merges onto the same rows. Pages through all
    records instead of reading a fixed first page.
    """
    offset = 0
    synced = 0
    while True:
        page = c3.ExternalType.fetch({
            "limit": pageSize,
            "offset": offset,
            "include": "this"
        }).objs
        if not page:
            break

        cached_records = [
            c3.CachedExternalData.make({
                "id": record.id,
                "data": record,
                "last_synced": c3.DateTime.now()
            })
            for record in page
        ]
        c3.CachedExternalData.mergeBatch(cached_records)
        synced += len(cached_records)
        offset += pageSize

    return synced
```

## Field Name Mapping

External systems often use different naming conventions. Be aware of common patterns:

| System     | Convention       | Example                 |
| ---------- | ---------------- | ----------------------- |
| HubSpot    | `hs_` prefix     | `hs_ticket_status`      |
| Salesforce | `__c` suffix     | `Custom_Field__c`       |
| Jira       | camelCase        | `issueKey`, `statusId`  |
| Snowflake  | UPPER_SNAKE_CASE | `CUSTOMER_ID`           |
| Databricks | snake_case       | `user_id`, `created_at` |

Always refer to the external type definition in `src/external/` for the exact field names.

## Error Handling

External data sources can have connectivity issues. Implement proper error handling:

```python
def getExternalDataSafely(cls, recordId):
    try:
        return c3.ExternalType.forId(recordId).get("this")
    except Exception as e:
        C3.logger("ExternalFetch").error("External fetch failed for {}: {}", recordId, e)
        return None
```

```typescript
// Frontend error handling
const fetchExternalData = async () => {
  try {
    const data = await c3Action('ExternalType', 'fetch', { limit: 50, offset: 0 });
    return data;
  } catch (error) {
    // Show user-friendly error message
    throw new Error('Unable to connect to external data source. Please try again later.');
  }
};
```

## Testing with External Data

When testing code that uses external data:

1. **Use small datasets** in development
2. **Implement proper pagination** from the start
3. **Test with actual field names** from external system
4. **Handle edge cases** like missing data, null values
5. **Test connectivity failures** and timeout scenarios

## Checklist for External Data Integration

When integrating an external data source, verify:

- [ ] External type exists in `src/external/` folder
- [ ] All backend methods use the external type (not synthetic types)
- [ ] Frontend interfaces match external data structure
- [ ] Pagination is implemented (limit + offset)
- [ ] Field names match external system conventions
- [ ] Error handling is in place
- [ ] Data format assumptions are updated (enums, types, etc.)
- [ ] Filters are applied to reduce data transfer
- [ ] No `limit: -1` unless you truly want all objects! This is dangerous!
- [ ] TypeScript interfaces updated to match external schema

### Data Lake Sync Checklist (if using syncToDataLake)

- [ ] Source type is created and linked to FileSourceCollection
- [ ] `syncToDataLake` called BEFORE any `SourceFile.syncAll()` or `process()` calls (files must remain in inbox)
- [ ] `executePipeline` called immediately after `syncToDataLake` (CronJob only runs daily)
- [ ] Data verified with `df.count()` and `df.head()` using internal table name
- [ ] Queries use internal UUID table name (via `catalog.table('Name').tableName`), not logical name
- [ ] Partition expressions defined on the FIRST `syncToDataLake` call for large datasets

## Common Mistakes to Avoid

**For complete CRUD best practices, see the `c3-crud` skill**

❌ **Fetching all data without pagination**

```python
# Wrong
c3.ExternalType.fetch({"limit": -1})  # Never use -1 for external data!
```

❌ **Using synthetic data field names**

```python
# Wrong - assumes synthetic enum
if ticket.status == "Open"

# Correct - uses actual external field
if ticket.hs_ticket_status == "OPEN"
```

❌ **Not handling null values**

```python
# Wrong - may fail if field is null
name = customer.firstName.upper()

# Correct - safe null handling
name = customer.firstName.upper() if customer.firstName else "Unknown"
```

❌ **Ignoring external naming conventions**

```typescript
# Wrong - assumes camelCase
interface Ticket { createdDate: string; }

# Correct - uses actual field name
interface HubspotTicket { hs_createdate: string; }
```

## Summary

The key principles for Data Fusion integration are:

1. **Direct usage of external types** - Query external types directly without intermediate wrappers
2. **Always use pagination** - Never use `limit: -1` for external data
3. **Match external field names** - Use actual field names from the external system (e.g., `hs_ticket_status`, not `status`)
4. **Handle nulls gracefully** - External data often has missing values
5. **Sync to Data Lake for analytics** - Use `syncToDataLake` when you need Spark SQL queries on large datasets

### Data Lake Sync Workflow Summary

```
Upload file → Link source type → syncToDataLake() → executePipeline() → Verify with df.count()/head()
                  ↑                      ↓
          ⚠️ Do NOT call          CronJob (daily auto-sync)
          syncAll/process
          before this point!

⚠️ Query tables using internal name: catalog.table('Name').tableName → datasets.dfl.`<uuid>`
```

### Integration Steps

1. Find the external type in `src/external/`
2. Update all backend and frontend code to use the external type
3. Implement pagination (always use `limit` and `offset`)
4. Update field names and data format assumptions
5. Handle errors gracefully
6. Test with actual external data
7. **(Optional)** Sync to Data Lake — follow the complete workflow in "Syncing to Data Lake" above

For configuration and initial setup, users should use the Data Fusion UI in AI Studio. Once configured, follow these instructions to integrate the external data source into your application code.

**Related Documentation:**

- `references/transform/transform.md` - Creating Source types and transforms
- the `c3-crud` skill - CRUD operations, filtering, and pagination
