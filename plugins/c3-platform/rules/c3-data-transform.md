---
description: "Apply when working on C3 files matching **/metadata/Transform/**, **/canonical/**, **/source/**. C3 AI data transforms — Source, Canonical, Transform metadata"
trigger: model_decision
---
> Applies to C3 AI packages (identified by a `*.c3pkg.json` at the package root). Ignore in non-C3 projects.

# C3 AI Data Transform Patterns

These instructions guide C3 AI data transform development, focusing on converting raw customer data into persistable entities within the C3 AI Platform.

## Data Transform Project Structure

- Canonical C3 types live under the `src/canonical/` folder.
- Transform .js files live under the `metadata/Transform/` folder.
- Target types are defined in `.c3typ` files under the `src/` folder.

## 1. Relevant Type Definitions

### Source Types

Source types define the structure of raw data files (CSV, JSON, etc.) being ingested into the C3 platform. They map file columns to fields that can then be transformed into target entity types.

- Source type files should be in the `src/` directory (often under `src/source/`)
- Example File Path: `src/source/SourceOrder.c3typ`
- Naming convention: `Source<EntityName>.c3typ`

```c3typ
/**
 * Source type for ingesting Order data from CSV files.
 * Fields map directly to CSV column headers.
 */
type SourceOrder mixes Source {
  orderId: string
  customerName: string
  productDescription: string
  orderQuantity: int
  unitPrice: double
  orderDate: datetime
}
```

#### Using @ser Annotations for Column Name Mapping

When CSV column headers don't match valid C3 field names (spaces, special characters, reserved keywords), use `@ser(name="...")` to map them:

```c3typ
/**
 * Source type with @ser annotations for column name mapping.
 */
type SourceProduct mixes Source {
  // Map "Product ID" column to productId field
  @ser(name="Product ID")
  productId: string

  // Map "Unit Price ($)" column to unitPrice field
  @ser(name="Unit Price ($)")
  unitPrice: double

  // Map reserved keyword column names
  @ser(name="type")
  productType: string

  @ser(name="timestamp")
  recordTimestamp: datetime

  // Map columns with special characters
  @ser(name="manuf.acturer")
  manufacturer: string
}
```

#### Common @ser Use Cases

| Scenario           | CSV Column   | Field Definition                              |
| ------------------ | ------------ | --------------------------------------------- |
| Spaces in name     | `Order Date` | `@ser(name="Order Date") orderDate: datetime` |
| Special characters | `Price ($)`  | `@ser(name="Price ($)") price: double`        |
| Reserved keywords  | `type`       | `@ser(name="type") productType: string`       |
| Dots in name       | `mfg.code`   | `@ser(name="mfg.code") mfgCode: string`       |

### Canonical Types

Canonical type files should be in the src directory.
Example File Path: src/canonical/OrderCanonical.c3typ

```c3typ
type OrderCanonical mixes Canonical<OrderCanonical> {
  customerName: string
  productDescription: string
  orderQuantity: int
  unitPrice: double

  @ser(name="Order Date") // Example of serialization in canonical file
  orderDate: datetime
}
```

### Transform Examples

- Transform files should be in a Transform directory within the metadata directory
- Example File Path: metadata/Transform/CanonicalType-TargetType.js
- Naming convention: CanonicalType-TargetType.js

```javascript
data = {
  name: 'OrderCanonical-OrderSummary',
  source: 'OrderCanonical',
  target: 'OrderSummary',
  projection: {
    id: id,
    customer: { id: customerName },
    product: productDescription,
    quantity: orderQuantity,
    totalValue: multiply(orderQuantity, unitPrice), // Expression Engine function being used
    orderTimestamp: orderDate,
  },
};
```

```javascript
// This transform uses the `condition` field to filter the data
data = {
  name: 'OrderCanonical-OrderSummary',
  source: 'OrderCanonical',
  target: 'OrderSummary',
  condition: 'orderQuantity > 0', // Example condition
  projection: {
    id: id,
    customer: { id: customerName },
    product: productDescription,
    quantity: orderQuantity,
    totalValue: multiply(orderQuantity, unitPrice), // Expression Engine function being used
    orderTimestamp: orderDate,
  },
};
```

```javascript
// This transform uses the `transformer` field instead of the `projection` field to perform additional processing on the data
// ONLY USE THIS IF YOU NEED TO DO MORE THAN JUST A SIMPLE PROJECTION
data = {
  name: 'OrderCanonical-OrderSummary',
  source: 'OrderCanonical',
  target: 'OrderSummary',
  transformer: function (data) {
    var rowData = {
      id: data.id,
      customer: { id: data.customerName },
      product: data.productDescription.substring(0, 10),
      quantity: data.orderQuantity,
      totalValue: data.orderQuantity * data.unitPrice,
      orderTimestamp: data.orderDate,
    };
    return OrderSummary.make(rowData);
  },
};
```

### Target Types

Target type files should be in the src directory.
Example File Path: src/entity/OrderSummary.c3typ

```c3typ
entity type OrderSummary {
  customer: Customer
  product: string
  quantity: int
  totalValue: double
  orderTimestamp: datetime
}
```
