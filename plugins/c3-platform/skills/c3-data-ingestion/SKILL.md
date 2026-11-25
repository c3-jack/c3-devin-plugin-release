---
name: c3-data-ingestion
description: "Troubleshoot C3 Data Integration pipelines, author Source/Canonical types and Transforms, and connect external sources via Data Fusion."
---

# C3 AI Data Ingestion

Unified skill covering the full data ingestion lifecycle: pipeline troubleshooting, transform authoring, and external data source integration via Data Fusion.

## Reference Dispatch

| Task                                                                                                                                                                  | Reference File                                         |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------ |
| **Troubleshoot DI pipelines** — errors, queue recovery, credential issues, re-processing failed files                                                                 | Load `references/integration/integration.md`           |
| **Author transforms** — Source types, Canonical types, projection/transformer metadata, expression functions                                                          | Load `references/transform/transform.md`               |
| **Transform patterns catalog** — FK references, conditions, arrays, nested objects, one-to-many, identity                                                             | Load `references/transform/transform-patterns.md`      |
| **Integrate external data sources (Data Fusion)** — SQL (Snowflake, PostgreSQL, MySQL, Databricks, Redshift), file uploads, HubSpot, Jira, Salesforce, Data Lake sync | Load `references/datafusion/datafusion.md`             |
| **Preview/inspect source data** — readObjs, file reads, SQL connect, cloud messages                                                                                   | Load `references/integration/data-preview.md`          |
| **Platform type hierarchy** — Transform, Source, Canonical, SourceCollection, DataIntegStatus                                                                         | Load `references/integration/type-hierarchy.md`        |
| **Known issues & workarounds** — error patterns, retry strategies, version upgrade notes                                                                              | Load `references/integration/known-issues.md`          |
| **Investigation details** — detailed diagnostic code snippets per collection type                                                                                     | Load `references/integration/investigation-details.md` |
| **Agent interaction examples** — sample troubleshooting conversations and workflows                                                                                   | Load `references/integration/examples.md`              |

## Pipeline Overview

```
Raw File → SourceCollection → Source/Canonical Type → Transform → Target Entity
```

1. **SourceCollection** — groups data from a SourceSystem (files, SQL, cloud messages, APIs)
2. **Source type** — transient type mapping raw file columns to fields (`mixes Source`)
3. **Canonical type** — optional intermediate type for multi-step transforms (`mixes Canonical<T>`)
4. **Transform** — metadata mapping source fields to target entity fields
5. **Target entity** — persistable entity type stored in the database

## Key Principles

1. **Always check all three error locations** (DataIntegStatus, BatchQueue, SourceQueue)
2. **BatchQueue errors block SourceQueue** — investigate syncing before processing
3. **Prefer `projection` over `transformer`** — simpler, validated at compile time
4. **Transform name must match filename** — `SourceA-TargetB.js` → `name: 'SourceA-TargetB'`
5. **External types use pagination** — never `limit: -1` for Data Fusion sources
