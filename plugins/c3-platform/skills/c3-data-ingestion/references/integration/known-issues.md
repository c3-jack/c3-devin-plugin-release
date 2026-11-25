# Known Issues & Workarounds

Reference tables for known C3 Data Integration issues, organized by status type.

## Credential & Authentication Issues

| Error                                                                                                   | Root Cause                                                       | Workaround                                                                    |
| ------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| `java.nio.file.AccessDeniedException: Operation failed: "Server failed to authenticate the request..."` | Parquet ser/deser credential issue                               | Update Azure credentials in FileSourceCollection OR upgrade to 8.9+           |
| `401 Unauthorized` or `403 Forbidden`                                                                   | Expired or invalid credentials (SAS token, API key, OAuth token) | Update credentials with valid token/key, then `BatchQueue.recoverFailed()`    |
| `com.amazonaws.services.s3.model.AmazonS3Exception: The AWS Access Key Id you provided does not exist`  | Invalid AWS credentials                                          | Update AWS credentials in `AwsCredentials`, then `BatchQueue.recoverFailed()` |
| `java.sql.SQLException: Login failed for user`                                                          | SQL credentials incorrect or expired                             | Update `SqlSourceSystem` credentials, then retry                              |

**General Credential Resolution:**

1. Test connectivity: `result = SourceCollection.forName("name").ping()` - check `result.reachable`
2. Update credentials on the appropriate system/collection
3. Retry failed operations: `BatchQueue.recoverFailed()`
4. Monitor progress: check DataIntegStatus states

## SourceStatus Issues

| Error                                                                      | Root Cause                                                        | Workaround       |
| -------------------------------------------------------------------------- | ----------------------------------------------------------------- | ---------------- |
| `No such file or directory!`                                               | Missing retry logic around reading source files                   | Retry or upgrade |
| `No more CSV records available!`                                           | Cloud providers can temporarily return 0-byte blobs when modified | Retry or upgrade |
| `java.io.UncheckedIOException: java.net.SocketException: Connection reset` | Network connectivity issue                                        | Retry            |

## SourceChunkStatus Issues

| Error                                                                                                                 | Root Cause                         | Workaround                                                        |
| --------------------------------------------------------------------------------------------------------------------- | ---------------------------------- | ----------------------------------------------------------------- |
| `Error invoking Java method SourceQueue#compute: Missing SourceChunk`                                                 | Chunking not completely idempotent | Re-process SourceFile from beginning OR upgrade to c3 server 8.9+ |
| `SourceQueue NPE Error java.lang.NullPointerException: Cannot invoke "c3.platform.data.integ.SourceChunkStatus.id()"` | Chunking not completely idempotent | Re-process SourceFile from beginning OR upgrade to c3 server 8.9+ |
| Special characters in CSV                                                                                             | Invalid CSV formatting             | Ensure properly formatted CSV or remove in pre-processing         |

## TransformStatus Issues

| Error                                                        | Root Cause                                         | Workaround                                                                      |
| ------------------------------------------------------------ | -------------------------------------------------- | ------------------------------------------------------------------------------- |
| `skipped` field not populated correctly                      | Per-object metrics not computed correctly          | Upgrade to 8.9                                                                  |
| `treatAsTimeZone` function creates `C3RuntimeException`      | Function implementation issue                      | Use custom JS `transformer` function with `Expr.eval` instead of C3 projections |
| Quotes in projection causing errors                          | Improper quote usage                               | Avoid using quotes unless it is a string literal                                |
| `Cannot invoke "Obj.type()" because "Array.first()" is null` | Null handling issue in transform with empty arrays | Upgrade                                                                         |
| Map column errors                                            | Map columns in transform projection                | Avoid map columns in transform projection                                       |
| Transform projection errors                                  | Implementation bug                                 | Upgrade                                                                         |

## TargetStatus Issues

| Error                                                                       | Root Cause                                                               | Workaround                                                                                                     |
| --------------------------------------------------------------------------- | ------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------- |
| `ERROR: duplicate key value violates unique constraint "c3_2_db_nextid_pk"` | High concurrency causing Postgres thrashing with short ID generation     | Increase `shortIdRange`, upscale Postgres, or decrease computing nodes; safe to retry                          |
| `Cassandra failure during read query at consistency QUORUM`                 | High concurrency; Cassandra unable to keep up                            | Upscale Cassandra or decrease computing nodes; safe to retry                                                   |
| `The specified ID '<id>' already exists for type <Type>`                    | `mergeBatch` not thread-safe; two threads hit create step simultaneously | Use `idempotent` flag on `DbTargetCollection.Config` to increase max retries and remove version from edit list |
| Null character causing persist failure                                      | 0x00 valid in Java/JS but not in Postgres                                | Pre-process source data to remove null characters                                                              |
| Custom JS transformer very slow                                             | Performance limitation of JS transformers                                | Use projection when possible                                                                                   |

## File Archiving Issues

| Error                    | Root Cause                       | Workaround                   |
| ------------------------ | -------------------------------- | ---------------------------- |
| Archived files disappear | C3 file archiving was not atomic | Upgrade or disable archiving |

## SourceQueue Issues

| Error                                                                   | Root Cause              | Workaround               |
| ----------------------------------------------------------------------- | ----------------------- | ------------------------ |
| `Cannot invoke "SourceChunkStatus.id()" because "<parameter1>" is null` | Chunking not idempotent | Retry or upgrade to 8.9+ |

## General DI Issues

| Issue                                                                                                     | Root Cause                                        | Workaround                                                                                          |
| --------------------------------------------------------------------------------------------------------- | ------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| Could not specify different merge includes for differently formatted files in same file source collection | Using merge include leading to unexpected results | Use `targetCollectionOverrides` on `SourceCollection.Config` to specify different TargetCollections |
| Various DI issues                                                                                         | Various causes                                    | Upgrade to latest version                                                                           |
| XML ser/deser failing                                                                                     | XML not supported                                 | No support for XML; use alternative format                                                          |
| `process` does not trigger DI                                                                             | Missing configuration                             | Pass `DataIntegSpec` with `process=true` when using `process`                                       |

## Common Credential Error Patterns

| Pattern                                                                       | Likely Cause                       |
| ----------------------------------------------------------------------------- | ---------------------------------- |
| `AccessDeniedException: Operation failed: "Server failed to authenticate..."` | Azure SAS token expired or invalid |
| `AmazonS3Exception: The AWS Access Key Id you provided does not exist`        | AWS credentials invalid            |
| `java.sql.SQLException: Login failed for user`                                | SQL credentials incorrect          |
| `401 Unauthorized`                                                            | API token or OAuth token expired   |

## Retry Strategy

### Safe to Retry

- Transient network errors (Connection reset, timeouts)
- Temporary database issues (QUORUM failures, short ID range exhaustion)
- SourceQueue errors (`SourceQueue.recoverFailed()`)
- File read errors due to temporary 0-byte blobs

### Requires Fix Before Retry

- Configuration errors (credentials, paths, content type)
- Data format issues (special characters, null characters)
- Transform logic errors
- Chunking errors in versions < 8.9 (requires re-processing from beginning)

## Version Upgrade Considerations

**Issues Resolved in 8.9+:**

- Chunking idempotency issues
- Per-object metrics in transforms
- File archiving atomicity
- Various transform and serialization issues
- Statuses stuck in 'initial' state behavior

**Recommendation:** When encountering known issues resolved in later versions, evaluate upgrade feasibility vs workaround implementation.

## Escalation Path

1. **First**: Post on community
2. **Second**: If no resolution, file platform ticket with detailed reproduction steps
3. **Key Success Factor**: Reproducibility - detailed tickets get resolved faster
