# C3 AI Backend Advanced Patterns

These instructions guide advanced C3 AI backend development focusing on service layers, complex type patterns, and business logic.

**Related skills:**

- For CRUD operations and Filter API: see `c3-crud`
- For Python-specific patterns: see `references/python/python.md`
- For JavaScript-specific patterns: see `references/javascript/javascript.md`
- For data transforms and canonicals: see `c3-data-ingestion`

## Language Selection Guidelines

**Choose the right implementation language:**

- **JavaScript (`.js`)**: Use for simple CRUD operations, data transformations, and general business logic
  - Faster for simple operations
  - Easier debugging and testing
- **Python (`.py`)**: Use for complex tasks, especially ML-related operations
  - Better for data science, ML models, and complex computations
  - Access to rich Python libraries (pandas, numpy, sklearn, etc.)

**Decision Rule**:

1. **If the user specifies a language preference (Python or JavaScript), use that**
2. **Otherwise, decide based on task complexity:**
   - Simple CRUD/data operations → JavaScript
   - Complex computations/ML/data science → Python

## 1. Advanced Type Definitions

### Relationships & References

Foreign key (fkey) references use the syntax `[ChildType](fkeyField)` where `fkeyField` is a field **actually declared on ChildType** that points back to the parent. You MUST verify the referenced field exists on the child type before writing the inverse collection.

**Rules for fkey references:**

1. The field name inside `(...)` must be a real field on the child type that has the parent type as its value type.
2. NEVER guess or assume fkey field names — always check the child type definition first.
3. Both sides of the relationship must be defined: the child type declares a forward reference (e.g., `qaPair: !ChatQAPair`), and the parent type declares the inverse collection (e.g., `feedback: [ChatExperimentFeedback](qaPair)`).
4. Avoid using field names that collide with platform reserved words (e.g., `type`, `make`, `meta`). If you encounter an fkey error and the field name might conflict with a platform identifier, rename the field with a prefix (e.g., `forComponent` instead of `component`).

```c3typ
// CHILD type — declares the forward reference field
entity type ChatExperimentFeedback {
  qaPair: !ChatQAPair  // ← This field name is what goes in the parent's (...)
  rating: int
  comment: string
}

// PARENT type — uses the child's field name in the inverse collection
entity type ChatQAPair {
  question: !ChatQuestion
  answer: ChatAnswer
  chat: !UserChat
  feedback: [ChatExperimentFeedback](qaPair)  // "qaPair" must exist on ChatExperimentFeedback
  pipeline: ChatPipeline
}
```

**Common error pattern (DO NOT DO THIS):**

```c3typ
// ❌ WRONG — declaring inverse ref without verifying the child has this field
entity type Project {
  tasks: [Task](parentProject)  // ERROR if Task has no "parentProject" field
}
```

**Correct approach:**

```c3typ
// ✅ Step 1: Verify or declare the forward reference on the child type
entity type Task {
  project: !Project  // Forward reference to the parent
}

// ✅ Step 2: Use the exact field name from the child in the parent's inverse collection
entity type Project {
  tasks: [Task](project)  // Matches the field on Task
}
```

### Mixins & Extensions

```c3typ
// Base type for auditable entities
type Auditable {
  auditLog: [AuditEntry](entity)
}

// Extend with mixins
entity type UserChat mixes Auditable {
  // chat-specific fields
}

// Type inheritance
entity type AdminUser extends AppUser {
  permissions: [Permission]
  lastAdminAction: datetime
}
```

**`mixes` vs `mixing` — there is no `mixin` keyword.** The example above uses **`mixes`**, which consumes a base type on a _declaration_ (the base is a plain `type X { }`, not `entity`). A separate keyword, **`mixing X`**, is a _value-type_ modifier meaning "`X` or any subtype that mixes it" (a polymorphic / self type). `mixing` is legal only in value-type positions — field types, method params/returns, and generic bounds — never as a declaration modifier.

```c3typ
// ✅ `mixing` — polymorphic / self type, only in value-type positions:
entity type Animal {
  buddy: mixing Animal                                                            // field: any Animal subtype
  makeFriend: member function(friend: !mixing Animal): !mixing Animal js-server   // self-type return
}
type Crustacean<T: mixing Invertebrate> mixes Invertebrate { }                    // generic bound on T
// ❌ WRONG — `mixin` is not a keyword; none of these parse (E no viable alternative / E missing EOF):
//   mixin type X { }   type X mixin { }   mixing type X { }   — a reusable base is `type X { }`, consumed with `mixes X`.
```

### Reserved Field Names

Entity types inherit methods from `Obj` (the universal base), `Persistable`, and `Fetchable`. A field whose name matches an inherited method fails to load with:
`<pkg>.<Type>.<field>: redeclaring method as field!`

Confirmed colliding names (not exhaustive — these base types expose many methods): `type`, `make`, `at` (on `Obj`), `scan` (on `Fetchable`/`Persistable`), `schema` (on `Persistable`). When a field name mirrors a platform method/accessor, prefix it (e.g. `eventTime`, `scanRef`, `docSchema`) rather than guess. (`id`, `name`, `meta`, and `version` are a separate concern — they are auto-managed fields, see section 7 — don't redefine them.)

If a field that collides with an inherited method was also meant to be an fkey target, the parent's inverse collection additionally fails with `type <Child> does not have field '<name>' used in the fkey ref` (the field never registered). Prefix the field on the child and use that exact name in the inverse collection. (See "Relationships & References" above for the general fkey rule: the named field must actually exist on the child.)

### Complex Field Types

```c3typ
entity type DataPipeline {
  config: json  // JSON configuration
  processors: map<string, ProcessorConfig>  // Key-value mapping
  inputSources: set<DataSource>  // Unique set of sources
  schedule: CronExpression  // Custom type

  // Computed properties
  isActive: function(): boolean py
  nextRunTime: function(): datetime py
}
```

### Stream Functions & Agents

```c3typ
entity type UserChat {
  // Streaming response for real-time chat
  askQuestion: function(chatId: string, question: string, context: ProjectState): stream<string> py-agents
  // Batch processing
  processMultipleChats: function(chatIds: [string]): [ChatResult] py
  // Native Python objects
  getAnalytics: function(): native py
}
```

## 2. Service Layer

### Type Definition with Methods

Methods can be implemented in either JavaScript or Python. Use the `py` suffix to specify Python, or `js-server` for server-side JavaScript.

```c3typ
entity type Sensor {
  windTurbine: !WindTurbine  // Forward reference — this field name is used in the inverse below
  temperature: double
  humidity: double
}

entity type WindTurbine {
  status: string enum('Operational','Maintenance','Offline')
  sensors: [Sensor](windTurbine)  // "windTurbine" verified to exist on Sensor above
  facility: Facility
  // JavaScript implementation (simple CRUD - preferred)
  getWindTurbine: function(turbineId: string): WindTurbine js-server
  getAllTurbines: function(): [WindTurbine] js-server
  // Python implementation (complex/ML tasks - preferred)
  predictMaintenanceNeeds: function(): native py
  analyzePerformancePatterns: function(dateRange: string): json py
}
```

### Field Types

- Primitive types: `int`, `double`, `string`, `boolean`, `datetime`, `binary`, `json`.
- Collections: arrays (`[Type]`), sets (`set<Type>`), maps (`map<Type1,Type2>`).
- Use `native` instead of specifying a type to return native Python/JavaScript objects
- Use `!` to mark required fields (e.g., `id: !string`).
- Note: `make` is a reserved keyword and CANNOT be a field/function name.
- All entity types have `id`, `name`, `meta`, and `version` as default fields—you should NEVER add them to the `.c3typ`.
- Put field and parameter defaults in the `.c3typ` declaration, not in the `.js`/`.py` body or signature.

### Polymorphism

To specialize a method in a subtype, declare it with `~ js-server` in the subtype's `.c3typ` (e.g. `execute: ~ js-server`) and implement it in the subtype's `.js`. C3 dispatches on the actual instance type; do not branch on type names or field presence in the parent.

## 3. Implementing Methods

Method implementations live alongside `.c3typ` files in `src/`. Choose JavaScript or Python based on the complexity of your logic.

### JavaScript Implementation (`.js` files)

**Preferred for**: Simple CRUD operations, data transformations, basic business logic

- Do **not** create classes. The only top-level functions in the file are the methods declared on the type's `.c3typ`; an internal helper is declared there too (`private function`) and called as `this.helper()` (JS) or `cls.helper()` (Python). No `_underscore` helpers, no module-level constants or variables.
- Do **not** use `c3` prefix (unlike Python) - types are globally available.
- Example:

  ```javascript
  function getWindTurbine(turbineId) {
    return WindTurbine.forId(turbineId).get('this, sensors.this');
  }

  function getTurbinesInDateRange(start, end) {
    return WindTurbine.fetch({
      limit: 200,
      include: 'this, sensors.this',
      excludeMeta: true,
      filter: Filter.gt('meta.created', start).and(Filter.lt('meta.created', end)),
      order: 'descending(meta.created)',
    }).objs;
  }
  ```

### Python Implementation (`.py` files)

**Preferred for**: Complex tasks, ML operations, data science workflows, advanced computations

- Do **not** create classes. The only top-level functions in the file are the methods declared on the type's `.c3typ`; an internal helper is declared there too (`private function`) and called as `this.helper()` (JS) or `cls.helper()` (Python). No `_underscore` helpers, no module-level constants or variables.
- Each method receives `cls` as the first parameter for static functions.
- Use `c3.<TypeName>` prefix to access types.
- Example:

  ```python
  def getWindTurbine(cls, turbineId):
      return c3.WindTurbine.forId(turbineId).get("this, sensors.this")

  def getTurbinesInDateRange(cls, start, end):
      return c3.WindTurbine.fetch({
          "limit": 200,
          "include": "this,sensors.this",
          "excludeMeta": True,
          "filter": c3.Filter.gt("meta.created", start)
                      .and_(c3.Filter.lt("meta.created", end)),
          "order": "descending(meta.created)"
      }).objs
  ```

**Key Differences**:

- JavaScript: No `c3` prefix, no `cls` parameter, use `.and()` for filters
- Python: Requires `c3` prefix, `cls` parameter, use `.and_()` for filters

**Common to Both**:

- Use `<TypeName>.forId(...)`, `fetch()`, and filter utilities
- When using fetch, you MUST add `"include": "this, objectField1.this, objectField2.this"`. For fields that are other objects, you must add the fieldName.this to fetch the entire object instead of just the id.
- Ensure all implementations satisfy any provided Jasmine tests.

## 4. Seeding Data

Seed data only when the task asks for it, never as a placeholder. Place JSON at `seed/<Pkg.Type>/<Pkg.Type>.json` using the full namespaced type name (short names failed sync for namespaced types). In a package this change creates (its namespace type is new), use `data/<Pkg.Type>/<Pkg.Type>.json` instead: seed/ there fails the first syncs with "Missing TypeMeta <Pkg>" and "Unable to determine C3 type name from seed file".

- Each object must include `"id"` plus all `!`-required fields:

  ```json
  [{ "id": "seed_turbine_us_1", "identifier": "WT-US-001", "status": "Operational", "facility": "seed_facility_us" }]
  ```

## 5. Backend Type Examples

Canonical type files go in the `src` directory, e.g. `src/canonical/CanonicalType.c3typ`:

```c3typ
type OrderCanonical mixes Canonical<OrderCanonical> {
  customerName: string
  productDescription: string
  orderQuantity: int
  unitPrice: double

  @ser(name="Order Date")
  orderDate: datetime
}
```

## 6. Best Practices

- Refer to `references/python/python.md` for Python-specific patterns and `references/javascript/javascript.md` for JavaScript-specific patterns.
- Keep the backend focused on business logic. Use the platform logger (`C3.logger` / `Logger.for` in tests) with `{}` format strings, never string concatenation, and never `print`/`console.log`.
- Review and lint all `.py` files for syntax and style consistency before committing.
- Never fill out 'meta' fields anywhere, they are automatically populated.

## 7. Things to Avoid

- **Do NOT create README.md files in C3 packages** - they are not part of the C3 package structure
- Do not use `console.log` or `print` for logging; use the platform logger
- Do not manually populate `meta`, `id`, `type`, or `version` fields - these are auto-generated
- Do not name a field after an inherited method (`type`, `make`, `at` on `Obj`; `scan` on `Fetchable`/`Persistable`; `schema` on `Persistable`; among others) - it fails with `redeclaring method as field!`. Prefix instead, e.g. `eventTime`, `scanRef`, `docSchema`. (`id`, `name`, `meta`, `version` are auto-managed fields - covered above.) See "Reserved Field Names" under section 1.
- Do not write `mixin type X`, `mixing type X`, or `type X mixin` - these fail to parse. Declare a base as a plain `type X { }` and consume it with `mixes X`; `mixing X` is only a value type ("X or any subtype that mixes it"). See "Mixins & Extensions" under section 1.
