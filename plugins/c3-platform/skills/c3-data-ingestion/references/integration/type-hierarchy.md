# Platform Type Hierarchy

C3 Data Integration platform types and their relationships.

## Type Hierarchy Diagram

```
Source (base for all source data types)
  └── Canonical<T> (intermediate representations, extends Source)

SourceSystem (connection/credential container)
  ├── FileSourceSystem
  ├── SqlSourceSystem
  └── ExternalSourceSystem

SourceCollection (groups data from a SourceSystem)
  ├── FileSourceCollection
  ├── ContentSourceCollection
  ├── CloudMessageSourceCollection
  ├── ApiSourceCollection
  └── ExternalSourceCollection
        └── SqlSourceCollection

Sources (abstract - represents a batch of source data)
  └── SourceFile (entity, per-file tracking)

Transform (Metadata - maps source → target via projection/condition/transformer)

TargetCollection (controls how transformed data is persisted)
  └── DbTargetCollection

DataIntegStatus (base status tracking)
  ├── SourceStatus
  ├── SourceChunkStatus
  ├── TransformStatus
  └── TargetStatus

Queues:
  SourceQueue → SourceQueueBase → InvalidationQueue (async source processing)
  BatchQueue → InvalidationQueue (async batch job processing)
```

## Core Types

### Transform

The central metadata type that defines how to map source fields to target fields. Mixes `Metadata`, `Named`, `JsSerializable`.

**Key fields:** `source` (Source/Canonical type to transform FROM), `target` (entity type to transform TO), `targetCollection` (optional persistence override), `condition` (filter expression applied before transformation), `projection` (declarative field mapping as JSON), `transformer` (imperative transform function).

**Key methods:** `validate()`, `isIdentity()`, `sourceFieldPaths()`, `targetFieldPaths()`, `transform()`, `transformBatch()`.

Key points:

- When both `projection` and `transformer` are defined, `transformer` takes precedence — prefer defining only one
- `condition` applies before either projection or transformer
- `isIdentity()` returns true when neither projection nor transformer is defined

### Source

Base type for transient data ingested from external files. Fields are `not persistable` by default. Key fields: `sourceSystem`, `timestamp`, `sourcesId`, `sourceFileEncodedPath`, `sourceFileUrl`.

**Key methods:** `myDirectTransforms()`, `allReachableTransforms()`, `allTargetTypes()`, `process()`, `processBatch()`, `transformSource()`.

### Canonical

Extends Source for multi-step transform intermediaries. Generic parameterized.

Usage in concrete types: `type MyCanonical mixes Canonical<MyCanonical> { ... }`

### SourceCollection

Groups data sources from a SourceSystem. Generic parameterized with Config. Mixes `Configurable<C>`, `Metadata`, `Named`. Key fields: `source` (the Source type), `sourceSystem` (the SourceSystem it reads from), `external` (whether this is a non-file source).

**Key methods:** `readObjs()`, `inferSourceType()`, `process()`, `startOnScheduleMode()`, `stopOnScheduleMode()`, `processCron()`, `collectionsForSourceType()`.

### FileSourceCollection

Most common SourceCollection subtype — reads files from an inbox directory.

**Key methods:** `inboxUrl()` (URL of inbox directory), `listFiles()`, `forUrlOrEncodedPath()`, `fileInfo()`.

### SourceFile

Entity type that tracks individual files through the DI pipeline. Mixes `Sources`. Has a `status: SourceStatus` field.

**Key methods:** `sync()`, `syncAll()`, `processAll()`, `processBatch()`.

### DataIntegStatus Hierarchy

Tracks processing status through each pipeline stage. Base type `DataIntegStatus` is an extendable entity type with fields: `state` (enum: initial, processing, completed, failed, rejected), `count`, `successful`, `failed`, `firstError`, `transforms`, `targets`.

Subtypes:

- **SourceStatus** — per-source-file status; adds `sourceCollectionName`, `chunks`
- **TransformStatus** — per-transform status; adds `transformName`
- **TargetStatus** — per-target-type status; adds `targetType`, `dbStats`

### DataIntegSpec

Runtime processing options passed to `process()`, `syncAll()`, etc. Key fields: `synchronous`, `process`, `sourceFilesBatchSize`, `numErrorsToAbort` (default -1 = never abort), `numRetries`, `processMode` (default MANUAL), `doNotArchiveSources`, `doNotArchiveFailedSources`.

### DataIntegFields (SourceCollection Config)

Design-time configuration shared by SourceCollection.Config and DataIntegSpec.

Key fields for CSV handling:

- `csvHeaderOverride: string` — override CSV header
- `csvDelimiterOverride: string` — override CSV delimiter
- `csvEscapeCharOverride: string` — override escape character
- `csvQuoteCharOverride: string` — override quote character
- `noCsvHeader: boolean` — CSV has no header row
- `csvFormat: map<string, Format>` — per-column format overrides
- `failOnExtraFields: boolean` — fail if file has fields not in Source type
- `ignoreBadContent: boolean` — skip malformed rows
- `ignoreValueConversionErrors: boolean` — skip rows with type conversion errors
