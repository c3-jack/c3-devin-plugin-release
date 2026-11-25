---
name: c3-backend-code
description: "Implement C3 backend methods in Python and JavaScript: namespaces, object lifecycle, fetch/filter, hooks, service layers, and type definitions."
---

# C3 AI Implementation Guide

This consolidated skill covers all aspects of implementing backend methods in C3 AI applications — Python, JavaScript, and shared backend patterns.

**Related skills:**

- For CRUD operations and Filter API: see `c3-crud`
- For data transforms and canonicals: see `c3-data-ingestion`

## Reference Dispatch

| Task                                                                            | Reference File                                              |
| ------------------------------------------------------------------------------- | ----------------------------------------------------------- |
| Python method implementation (c3 namespace, `cls`/`this`, typing, immutability) | `references/python/python.md`                               |
| JavaScript method implementation (global namespace, `var`, `.with*`, streaming) | `references/javascript/javascript.md`                       |
| Backend patterns (type definitions, service layers, mixins, seeding) | `references/backend/backend.md`                             |
| Language selection (JS vs Python decision)                                      | `references/backend/backend.md` § Language Selection        |
| Advanced type definitions (relationships, extensions, stream functions)         | `references/backend/backend.md` § Advanced Type Definitions |
| Lifecycle hooks (`beforeCreate`, `afterCreate`, etc.)                           | `references/javascript/javascript.md` § Advanced Patterns   |
| CRUD operations in Python                                                       | `references/python/python.md` § CRUD Essentials             |
| CRUD operations in JavaScript                                                   | `references/javascript/javascript.md` § CRUD Operations     |
| Fetch & Filter in Python                                                        | `references/python/python.md` § Fetch & Filter              |
| Fetch & Filter in JavaScript                                                    | `references/javascript/javascript.md` § Fetch & Filter Data |

## Quick Language Selection

| Scenario                                 | Language      | Reason                                          |
| ---------------------------------------- | ------------- | ----------------------------------------------- |
| User explicitly requests Python or JS    | Use requested | User preference takes precedence                |
| Simple CRUD / data transformations       | JavaScript    | Faster execution, simpler syntax                |
| Complex computations / ML / data science | Python        | Rich library ecosystem (pandas, numpy, sklearn) |
| Lifecycle hooks (`beforeCreate`, etc.)   | JavaScript    | Platform convention                             |
| Stream functions with `py-agents`        | Python        | Agent runtime requirement                       |

## Key Differences at a Glance

| Aspect                    | Python               | JavaScript                  |
| ------------------------- | -------------------- | --------------------------- |
| Type access               | `c3.TypeName`        | `TypeName` (global)         |
| Static method first param | `cls`                | _(none)_                    |
| Member method first param | `this`               | `this` (implicit)           |
| Filter chaining           | `.and_()`            | `.and()`                    |
| Variable declaration      | Standard Python      | `var`                       |
| Object creation           | `c3.Type(field=val)` | `Type.make({ field: val })` |
| Immutable update          | `.withField(val)`    | `.withField(val)`           |

## Common Rules (Both Languages)

1. **Do NOT create classes, and no file-level helpers** — every function in the `.py`/`.js` file is a method declared on the type's `.c3typ` (internal ones as `private function`, called via `cls.x()` / `this.x()`). No `def _parseStamp(...)`, no `function _chunkSize()`, no module-level constants or variables.
2. **Immutability** — C3 objects are immutable; use `.with*` methods to create modified copies.
3. **Fetch includes** — Always specify `include: "this, refField.this"` to fetch referenced objects.
4. **Batch over loops** — Use `mergeBatch` / `createBatch` instead of looping single operations.
5. **Logging** — Use the platform logger (`C3.logger` / `Logger.for` in tests) with `{}` format strings, never string concatenation, and never `print`/`console.log`.
6. **No `meta` fields** — They are auto-populated by the platform.
7. **Persist with make + merge** — `Type.make({id, ...}).merge({mergeInclude: 'a, b'})`; use `.with*` only for in-memory edits.
8. **Defaults live in the `.c3typ`**, not in method bodies or signatures.
9. **Polymorphism** — Override a parent method in a subtype with `~ js-server` in the subtype's `.c3typ`; do not branch on type names.

## Smoke-Test Methods You Write

After implementing each custom method, smoke-test it against real seed data with `c3 exec -s $C3_SNE_URL/<app> -t $C3_AUTH_TOKEN '<js>'` (add `--py` for Python) to confirm it returns the expected shape and doesn't throw. This catches typos, bad filters, and wrong includes at write-time.

```javascript
// JavaScript — c3 exec (preferred)
Car.getAvailableFleet('2025-02-01')
```

```python
# Python — c3 exec --py
c3.Car.getAvailableFleet('2025-02-01')
```

Built-in CRUD (`fetch` / `create` / `upsert`) does NOT need this; smoke-test only methods you wrote.
