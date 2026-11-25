---
name: c3-fetch-include
description: Use when a backend method fetches or returns an entity whose object/reference fields must be populated.
---

Fetch with include, never loop fetches, never reimplement fetch. In Python:

```python
def getBookWithLoans(cls, bookId):
    result = c3.Library.Book.fetch({"filter": c3.Filter.eq("id", bookId), "limit": 1, "include": "this, loans.this"})
    return result.objs[0] if result.objs else None
```

In JS, for one entity by id: `Library.Book.forId(id).get("this, loans.this")`. For counts or grouped values use evaluate() instead of fetching rows.
