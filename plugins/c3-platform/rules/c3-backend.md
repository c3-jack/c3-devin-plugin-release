---
description: "Apply when working on C3 files matching **/*.c3typ, **/src/**/*.py, **/src/**/*.js. C3 AI backend: type definitions, service layer, JS/Python methods"
trigger: model_decision
---
> Applies to C3 AI packages (identified by a `*.c3pkg.json` at the package root). Ignore in non-C3 projects.

# C3 AI Backend Advanced Patterns

These instructions guide advanced C3 AI backend development focusing on service layers, complex type patterns, and business logic. For basic CRUD operations, see the `c3-crud` rule.

## Language Selection Guidelines

**Choose the right implementation language:**

- **JavaScript (`.js`)**: Use for simple CRUD operations, data transformations, and general business logic
  - See the `c3-javascript` rule for detailed JS patterns
  - Faster for simple operations
  - Easier debugging and testing
- **Python (`.py`)**: Use for complex tasks, especially ML-related operations
  - See the `c3-backend-code` skill (`references/python/python.md`) for detailed Python patterns
  - Better for data science, ML models, and complex computations
  - Access to rich Python libraries (pandas, numpy, sklearn, etc.)

**Decision Rule**:

1. **If the user specifies a language preference (Python or JavaScript), use that**
2. **Otherwise, decide based on task complexity:**
   - Simple CRUD/data operations → JavaScript
   - Complex computations/ML/data science → Python

## 1. Advanced Type Definitions

### Relationships & References

```c3typ
entity type ChatQAPair {
  question: !ChatQuestion
  answer: ChatAnswer
  chat: !UserChat  // Parent reference
  feedback: [ChatExperimentFeedback](qaPair)  // Inverse relationship
  pipeline: ChatPipeline
}
```

### Mixins & Extensions

```c3typ
// Base mixin for auditable entities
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
entity type WindTurbine {
  status: string enum('Operational','Maintenance','Offline')
  sensors: [Sensor](windTurbine)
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
- All entity types have `id` as a field as default so you should NEVER add it to the `c3typ`.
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

## 4. Seeding Data (`seed/` JSON files)

- Seed data only when the task asks for it, never as a placeholder. Place JSON at `seed/<Pkg.Type>/<Pkg.Type>.json` using the full namespaced type name (short names failed sync for namespaced types). In a package this change creates (its namespace type is new), use `data/<Pkg.Type>/<Pkg.Type>.json` instead: seed/ there fails the first syncs with "Missing TypeMeta <Pkg>" and "Unable to determine C3 type name from seed file".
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

## 6. Writing and Checking Files

- Write type and implementation files directly, then build them with `c3 sync` (c3-sync skill).
- Smoke-test each new method on the env with `c3 exec -s $C3_SNE_URL/<app> -t $C3_AUTH_TOKEN '<js>'` (add `--py` for Python).
- For Python-specific patterns see the `c3-backend-code` skill (`references/python/python.md`); for JavaScript see the `c3-javascript` rule

## 7. Best Practices

- Maintain strict TypeScript typing in frontend API calls (`c3Action` usage is defined in frontend instructions).
- Keep the backend focused on business logic. Use the platform logger (`C3.logger` / `Logger.for` in tests) with `{}` format strings, never string concatenation, and never `print`/`console.log`.
- Review and lint all `.py` files for syntax and style consistency before committing.
- Never fill out 'meta' fields anywhere, they are automatically populated.
- Do not put an applyTo block anywhere

## 8. Things to Avoid

- **Do NOT create README.md files in C3 packages** - they are not part of the C3 package structure
- Do not use `console.log` or `print` for logging; use the platform logger
- Do not manually populate `meta`, `id`, `type`, or `version` fields - these are auto-generated
- Do not use `make` or `type` as field names - these are reserved keywords
