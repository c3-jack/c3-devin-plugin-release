# C3 Data Transform Authoring

> **Scope boundary:** This reference covers **standalone transform authoring** — creating Source types, Canonical types, and Transform JS files as self-contained artifacts. If the transform is part of a **Data Integration (DI) flow** (i.e., data arrives via a SourceCollection and is ingested into a target entity), use the integration reference (`../integration/integration.md`) instead — it owns the full DI pipeline including transform generation within that context. If you are unsure which applies, prefer the integration reference.

Create and maintain C3 data transforms that convert raw data (CSV, JSON, etc.) into persistable entity types. For the full DI pipeline overview, platform type hierarchy, and pipeline troubleshooting, see `../integration/integration.md`.

## Workflow

Authoring a data transform involves these steps:

1. Identify the raw data schema (CSV columns, JSON fields)
2. Create a Source type matching the raw schema
3. Create the target entity type (if it doesn't exist)
4. Write the Transform JS file mapping source → target
5. _(Optional)_ Create intermediate Canonical types for multi-step transforms

## File Layout & Naming

| Artifact       | Location                | Naming Convention                                      |
| -------------- | ----------------------- | ------------------------------------------------------ |
| Source type    | `src/source/`           | `Source<Entity>.c3typ`                                 |
| Canonical type | `src/canonical/`        | `<Entity>Canonical.c3typ` or `Canonical<Entity>.c3typ` |
| Target entity  | `src/` or `src/entity/` | `<Entity>.c3typ`                                       |
| Transform JS   | `metadata/Transform/`   | `<SourceType>-<TargetType>.js`                         |

## 1. Source Types

Source types are **transient** (not persisted). Fields are `not persistable` by default. They map directly to columns in raw data files.

```c3typ
type SourceOrder mixes Source {
  orderId: string
  customerName: string
  productDescription: string
  orderQuantity: int
  unitPrice: double
  orderDate: datetime
}
```

### @ser Annotations for Column Mapping (File/Cloud Message Sources Only)

`@ser` annotations apply only to Source types read via files (CSV, JSON, etc.) or cloud messages. When CSV column headers contain spaces, special characters, or reserved keywords, use `@ser(name="...")`:

```c3typ
type SourceProduct mixes Source {
  @ser(name="Product ID")
  productId: string

  @ser(name="Unit Price ($)")
  unitPrice: double

  @ser(name="type")
  productType: string
}
```

| Scenario      | CSV Column   | Field Definition                              |
| ------------- | ------------ | --------------------------------------------- |
| Spaces        | `Order Date` | `@ser(name="Order Date") orderDate: datetime` |
| Special chars | `Price ($)`  | `@ser(name="Price ($)") price: double`        |
| Reserved word | `type`       | `@ser(name="type") productType: string`       |
| Dots          | `mfg.code`   | `@ser(name="mfg.code") mfgCode: string`       |

### Schema Name for SQL Sources

For SQL-backed sources (`SqlSourceCollection`), use `schema name` instead of `@ser` to map fields to database column names:

```c3typ
type SourceProduct mixes Source {
  productId: string schema name 'PRODUCT_ID'
  unitPrice: double schema name 'UNIT_PRICE'
  productType: string schema name 'TYPE'
}
```

## 2. Canonical Types

Canonical types extend Source and serve as intermediate representations for multi-step transforms. They use generic parameterization:

```c3typ
type OrderCanonical mixes Canonical<OrderCanonical> {
  customerName: string
  productDescription: string
  orderQuantity: int
  unitPrice: double
  orderDate: datetime
}
```

Use Canonical when: the same source feeds multiple target entities, or a chain of transforms is needed (Source → Canonical → Target).

## 3. Transform JS Files

Transform files are metadata JS files in `metadata/Transform/`. Each file defines a single `data` object.

### Required Fields

```javascript
data = {
  name: 'SourceType-TargetType', // Must match filename (without .js)
  source: 'SourceType', // Source or Canonical type name
  target: 'TargetType', // Target entity type name
  // Then ONE of: projection, transformer, or neither (identity)
};
```

### Choose Your Approach

| Approach           | When to Use                                                               |
| ------------------ | ------------------------------------------------------------------------- |
| `projection`       | Simple field mapping, expressions, FK references — **prefer this**        |
| `transformer`      | Complex imperative logic, one-to-many, loops, conditionals beyond ternary |
| Neither (identity) | Source and target have identical schema                                   |

### Projection Transforms (Preferred)

Projections declaratively map source fields to target fields using C3 expression engine syntax.

For the complete catalog of projection patterns (FK references, expressions, arrays, nested objects, conditions, etc.), see [transform-patterns.md](transform-patterns.md).

**Quick examples:**

```javascript
// Simple field mapping
data = {
  name: 'SourceOrder-OrderSummary',
  source: 'SourceOrder',
  target: 'OrderSummary',
  projection: {
    id: orderId,
    customer: { id: customerName }, // FK reference
    product: productDescription, // Direct mapping
    quantity: orderQuantity,
    totalValue: orderQuantity * unitPrice,
    orderTimestamp: orderDate,
  },
};
```

```javascript
// With condition filter
data = {
  name: 'SourceOrder-OrderSummary',
  source: 'SourceOrder',
  target: 'OrderSummary',
  condition: orderQuantity > 0,
  projection: {
    /* ... */
  },
};
```

### Transformer Functions

Use `transformer` only when projection is insufficient. The function receives a source object and returns an array of target objects.

```javascript
data = {
  name: 'SourceOrder-OrderSummary',
  source: 'SourceOrder',
  target: 'OrderSummary',
  transformer: function (srcObj) {
    var result = OrderSummary.make({
      id: srcObj.orderId,
      product: srcObj.productDescription.substring(0, 50),
      totalValue: srcObj.orderQuantity * srcObj.unitPrice,
    });
    return [result]; // Must return array
  },
};
```

For advanced transformer patterns (one-to-many, array iteration, merge), see [transform-patterns.md](transform-patterns.md).

## 4. Expression Engine Functions

Projections and conditions support C3 expression engine functions. Common ones include `concat()`, `upperCase()`, `lowerCase()`, `replace()`, `split()`, `exists()`, `md5()`, `dateTime()`, `dimensionCreator()`, and the ternary operator `? :`. Arithmetic operators (`+`, `-`, `*`, `/`) are also supported directly in projection expressions.

### Discovering Available Functions

1. **Platform functions**: Read `ExpressionEngineFunction.c3typ` in the platform source (`platform/platform/src/main/c3/platform/src/expr/stdlib/ExpressionEngineFunction.c3typ`). It defines all built-in functions with their overloads and signatures.
2. **Package-custom functions**: Search the current package for types that extend `ExpressionEngineFunction` — packages can register custom expression functions usable in projections. Search for `extends ExpressionEngineFunction` or `mixes ExpressionEngineFunction` in `src/**/*.c3typ`.

Always check both sources before telling the user a function doesn't exist.

## 5. Testing Transforms

Use `DataIntegrator#transformSources` to preview transform output without persisting anything. This is intended for small datasets (10–20 objects).

### Option A: With Dummy Data (no SourceCollection needed)

Construct source objects with `SourceType#make` and pass them directly:

```javascript
var objs = [
  SourceOrder.make({
    orderId: 'ORD-001',
    customerName: 'Acme',
    productDescription: 'Notebook',
    orderQuantity: 5,
    unitPrice: 10.0,
  }),
  SourceOrder.make({
    orderId: 'ORD-002',
    customerName: 'Globex',
    productDescription: 'Gadget',
    orderQuantity: 3,
    unitPrice: 25.0,
  }),
];

var result = DataIntegrator.transformSources({
  transforms: [Transform.forName('SourceOrder-OrderSummary')],
  objs: objs,
  doNotThrowError: true,
});

result.objs; // Transformed target objects
result.errorsByTransform; // Errors per transform (if any)
```

```python
objs = [
    c3.SourceOrder(orderId='ORD-001', customerName='Acme', productDescription='Notebook', orderQuantity=5, unitPrice=10.0),
    c3.SourceOrder(orderId='ORD-002', customerName='Globex', productDescription='Gadget', orderQuantity=3, unitPrice=25.0),
]

result = c3.DataIntegrator.transformSources(c3.TransformSourcesSpec(
    transforms=[c3.Transform.forName('SourceOrder-OrderSummary')],
    objs=objs,
    doNotThrowError=True,
))

result.objs              # Transformed target objects
result.errorsByTransform # Errors per transform (if any)
```

### Option B: Read from SourceCollection

Read real source objects via `sourceCollectionSpecs` instead of constructing them manually:

```javascript
var result = DataIntegrator.transformSources({
  transforms: [Transform.forName('SourceOrder-OrderSummary')],
  sourceCollectionSpecs: [{ name: 'Orders', spec: { limit: 10 } }],
  doNotThrowError: true,
});

result.objs;
```

### Debugging Options

| Field               | Default | Description                                                        |
| ------------------- | ------- | ------------------------------------------------------------------ |
| `doNotThrowError`   | `false` | Capture errors in `errorsByTransform` instead of throwing          |
| `trackSources`      | `false` | Populate `sourceObjs` alongside `objs` for side-by-side comparison |
| `trackSourceFields` | `false` | Populate `sourceFieldsByTransform` with field-level data lineage   |
| `limit`             | `10`    | Max target objects returned                                        |
| `offset`            | `0`     | Skip first N results                                               |

### Verification Checklist

After running `transformSources`:

1. Check `result.objs` — are target fields populated as expected?
2. Check `result.errorsByTransform` — any transform errors?
3. Verify FK references resolve correctly (nested `{ id: ... }` objects)
4. Verify expression functions produced correct values
5. If using `condition`, confirm filtered rows are excluded

## Key Rules

1. **Prefer `projection` over `transformer`** — simpler, more maintainable, validated at compile time
2. **Transform name must match filename** — `SourceA-TargetB.js` must have `name: 'SourceA-TargetB'`
3. **FK references use nested object syntax** — `parent: { id: sourceField }` not `parent: sourceField`
4. **Transformer must return an array** — even for single-object transforms, wrap in `[]`
5. **Source fields are referenced by name** — in projections, use field names directly (no `srcObj.` prefix)
6. **Prefer defining only projection or transformer** — when both are defined, transformer takes precedence
7. **Use `@ser` for problematic column names** — spaces, special chars, reserved keywords
8. **Condition is applied before projection** — rows not matching the condition are skipped

## Platform Type Reference

For the complete platform type hierarchy (Transform, Source, Canonical, SourceCollection, DataIntegStatus, etc.), see `../integration/type-hierarchy.md`.
