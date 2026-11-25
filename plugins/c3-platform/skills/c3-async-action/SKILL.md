---
name: c3-async-action
description: Use when work must run as a background AsyncAction job so the caller doesn't block.
---
Use AsyncAction.submit(AsyncActionSpec). Read .vs-cache/platform/src/async/AsyncAction.c3typ and AsyncActionSpec.c3typ first and copy field names from there. Queue.ofAction does not exist. The worker must be rerun-safe: give each output row a deterministic id from its natural key (e.g. `orderId + '_' + lineNo`) and persist with `make({...}).merge({"mergeInclude": "<fields>"})` or `mergeBatch`, not `createBatch` with auto ids and a job reference, so running the job twice leaves the same rows and values. Delete only rows inside the run's own scope whose key it no longer produces, found by ids written this run vs ids stored (or a per-run id field), never by `rolledUpAt < startedAt`-style timestamp comparison. A job that appends on rerun is a bug: if two runs double the rows, it is not done. Declare the worker method on the type; no file-private helpers.
