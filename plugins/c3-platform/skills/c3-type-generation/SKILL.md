---
name: c3-type-generation
description: "Use when writing or editing .c3typ files: entity/value types, enums, fields, references, method signatures."
---

# C3 Type Generation

Write `.c3typ` files directly; there is no type-generation tool. The platform compiler (`c3 sync`, see the c3-sync skill) is the check.

## Instructions

1. **Start from what exists.** Read the neighbouring types in `src/` and copy their style (namespace prefix, doc comments, header). Look up any platform type you mix in or reference in `.vs-cache/platform/src/` before using it.

2. **Put the file in the right place.**
   - Entity and value types: `src/<TypeName>.c3typ` (the file name is the full type name, including any namespace, e.g. `src/Library.Book.c3typ`)
   - Canonical types: `src/canonical/<TypeName>.c3typ`
   - Implementations sit next to the type: `src/<TypeName>.py` or `src/<TypeName>.js`

3. **Fields.**
   - Never declare `id`, `name`, `meta` or `version` on an entity type; they come automatically. `make` and `type` are reserved and can't be field names.
   - Primitives: `int`, `double`, `string`, `boolean`, `datetime`, `binary`, `json`. Collections: `[Type]`, `set<Type>`, `map<K, V>`.
   - Required fields get `!` (e.g. `book: !Library.Book`).
   - Defaults go in the field definition, not in code. A new field on an existing entity must be optional or have a default, or existing rows break.
   - Enums: `status: string enum('Draft', 'Active', 'Closed')`.

4. **References and relationships.**
   - A reference field is the type name (`member: Library.Member`); a collection is `[TypeName]`.
   - Inverse (foreign-key) collections name the field on the child that points back: `loans: [Library.Loan](book)`.
   - Fetches that need referenced objects must include them: `"include": "this, member.this"`.

5. **Methods.** Declare the signature on the type with its runtime, then implement it in the same-named `.py` or `.js` file:
   `overdueLoans: function(memberId: !string): [Library.Loan] py`
   A method with no return value omits the return type; `void` is invalid. Every new method needs a Role grant in the same change.

6. **Build and check.** Sync (c3-sync skill) until two consecutive rounds show no build errors, then confirm the type on the env, e.g. `c3 exec -s $C3_SNE_URL/<app> -t $C3_AUTH_TOKEN 'String(C3.type("<FullTypeName>").fetchCount())'` for an entity type.

## Best Practices

- Match the doc-comment style of the neighbouring files; don't add comments that only restate the name.
- Don't write file-private or underscore helpers in the implementation file; declare each function on the type.
- Follow existing naming conventions in the codebase.
- If a Python method that uses a newly added field or enum value fails right after sync, the Python runtime may hold a stale type cache: re-run `c3 sync -f` before treating it as a code bug.
