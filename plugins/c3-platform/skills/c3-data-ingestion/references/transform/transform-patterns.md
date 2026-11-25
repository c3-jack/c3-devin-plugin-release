# Transform Patterns Reference

Complete catalog of C3 data transform patterns with examples.

> **Always set `id` in your transforms.** For regular entity types, every transform should produce a deterministic `id` so that re-running the same data yields the same records (idempotent upserts). Derive the `id` from source fields — via direct mapping, `concat()`, or `md5()` — rather than relying on auto-generation. There are rare exceptions (e.g., time-series measurements where the platform manages keys, or entity types backed by a KV store that auto-generate keys), but treating an explicit `id` as the default keeps data integration predictable and re-runnable.

## Table of Contents

- [Projection Patterns](#projection-patterns)
  - [A. Simple Field Mapping](#a-simple-field-mapping)
  - [B. FK References](#b-fk-references)
  - [C. Composite IDs with concat()](#c-composite-ids-with-concat)
  - [D. Condition Filtering](#d-condition-filtering)
  - [E. Expression Engine Functions](#e-expression-engine-functions)
  - [F. Ternary / Conditional Values](#f-ternary--conditional-values)
  - [G. Array Literals](#g-array-literals)
  - [H. Nested Object Structures](#h-nested-object-structures)
  - [I. Hash-Based IDs with md5()](#i-hash-based-ids-with-md5)
  - [J. String Parsing with split()](#j-string-parsing-with-split)
  - [K. String Constants](#k-string-constants)
  - [L. String Replacement](#l-string-replacement)
  - [M. Identity Transform](#m-identity-transform)
- [Transformer Patterns](#transformer-patterns)
  - [O. Simple Transformer](#o-simple-transformer)
  - [P. One-to-Many (Exploding)](#p-one-to-many-exploding)
  - [Q. Array Iteration (Dynamic Fields)](#q-array-iteration-dynamic-fields)
- [Multi-Step Transforms](#multi-step-transforms)
- [JSON Format Transforms](#json-format-transforms)

---

## Projection Patterns

### A. Simple Field Mapping

Direct source-to-target field mapping. Field names on the left are target fields, values on the right are source fields.

```javascript
data = {
  name: 'SourceWindTurbine-WindTurbine',
  source: 'SourceWindTurbine',
  target: 'WindTurbine',
  projection: {
    id: asset,
    turbineId: asset,
    location: location,
    power: power,
  },
};
```

### B. FK References

Create foreign key references to other entity types using nested object syntax with `{ id: sourceField }`.

```javascript
data = {
  name: 'SourceWindTurbine-WindTurbine',
  source: 'SourceWindTurbine',
  target: 'WindTurbine',
  projection: {
    id: asset,
    manufacturer: { id: manufacturer }, // FK to Manufacturer entity
    facility: { id: facilityId }, // FK to Facility entity
  },
};
```

For hierarchical relationships:

```javascript
projection: {
  id: concat(equipmentName, '_', tag),
  from: { id: equipmentName },            // FK to parent
  to: { id: tag },                        // FK to child
},
```

### C. Composite IDs with concat()

Generate IDs by concatenating multiple source fields:

```javascript
projection: {
  id: concat(asset, '_series'),
  windTurbine: { id: asset },
},
```

### D. Condition Filtering

Filter source rows before transformation using `condition`. Rows not matching are skipped.

**Existence checks:**

```javascript
data = {
  name: 'SourceMeasurement-Measurement',
  source: 'SourceMeasurement',
  target: 'Measurement',
  condition: exists(activePower) && exists(temperature) && exists(speed),
  projection: {
    parent: { id: concat(asset, '_series') },
    start: start_dt,
    activePower: activePower,
  },
};
```

**Equality checks:**

```javascript
data = {
  name: 'Canonical1-Canonical2',
  source: 'Canonical1',
  target: 'Canonical2',
  condition: startField == 'foo',
  projection: {
    id: id,
    name: name,
    endField: startField,
  },
};
```

**Combined conditions:**

```javascript
condition: exists(value) && status == 'active' && quantity > 0,
```

### E. Expression Engine Functions

Use C3 expression engine functions directly in projection values.

```javascript
projection: {
  id: id,
  name: concat(firstName, lastName),
  email: lowerCase(email),
  contactAddress: { line1: upperCase(addressLine1), city: upperCase(city) },
  note: exists(noteId) ? { id: concat(noteId, '_PER') } : null,
},
```

### F. Ternary / Conditional Values

Use ternary expressions for conditional field values:

```javascript
projection: {
  id: id,
  address2: exists(address1) ? upperCase(address1) + '-' + lowerCase(address1) : 'default_address_2',
  address1: address1,
  note: exists(noteId) ? { id: concat(noteId, '_PER') } : null,
},
```

### G. Array Literals

Create array fields from multiple source columns:

```javascript
projection: {
  id: contactId,
  phones: [phone1, phone2],
  bookmarks: [
    { name: upperCase(firstBkName), url: lowerCase(firstBkUrl) },
    { name: upperCase(secondBkName), url: lowerCase(secondBkUrl) },
  ],
},
```

Address components as array:

```javascript
projection: {
  id: servicePointId,
  address: {
    components: [
      { name: serviceStreetAddress },
      { name: serviceCity },
      { name: serviceState, abbr: serviceState },
      { name: servicePostalCode },
      { name: serviceCountry, abbr: serviceCountry },
    ],
  },
},
```

### H. Nested Object Structures

Build deeply nested target structures from flat source fields:

```javascript
projection: {
  id: userId,
  settings: {
    secretQuestionAnswers: [
      { question: secretQuestion1, answer: secretAnswer1 },
      { question: secretQuestion2, answer: secretAnswer2 },
    ],
    notificationPref: {
      allowed: notifAllowed,
      deliveryDest: {
        deliveryType: notifDeliveryPref,
        address: notifDeliveryAddress,
      },
    },
  },
},
```

### I. Hash-Based IDs with md5()

Generate unique IDs by hashing concatenated fields (useful when no natural key exists):

```javascript
projection: {
  id: md5(concat(eventStartDatetime, eventLossGrossQuantity, eventCauseCode, equipmentName)),
  startDate: eventStartDatetime,
  lossQuantity: eventLossGrossQuantity,
},
```

### J. String Parsing with split()

Extract parts of strings using `split()` with array indexing:

```javascript
projection: {
  id: split(id, '-')[0],   // Take first part before '-'
},
```

### K. String Constants

Assign static string values to target fields:

```javascript
projection: {
  id: concat(asset, '_series'),
  treatment: 'rate',         // Static string constant
},
```

### L. String Replacement

Use `replace()` to transform string values:

```javascript
projection: {
  id: serial_number,
  serialNumber: replace(serial_number, '---', '-'),
  manufacturer: manufacturer,
},
```

### M. Identity Transform

When source and target have identical schemas, omit both projection and transformer:

```javascript
data = {
  name: 'CanonicalMeterReading-ServicePointEvent',
  source: 'CanonicalMeterReading',
  target: 'ServicePointEvent',
};
```

---

## Transformer Patterns

Use `transformer` when you need imperative logic that projections cannot express.

### O. Simple Transformer

Basic one-to-one transformation with custom logic:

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
    return [result];
  },
};
```

### P. One-to-Many (Exploding)

Create multiple target objects from a single source object. Common when a flat source row implies a hierarchy — e.g., each row carries both a child and its parent:

```javascript
data = {
  name: 'CanonicalUser-TargetUser',
  source: 'CanonicalUser',
  target: 'TargetUser',
  transformer: function (srcObj) {
    var user1 = TargetUser.make({ id: srcObj.name, name: srcObj.name, parent: { id: srcObj.parentName } });
    var user2 = TargetUser.make({ id: srcObj.parentName, name: srcObj.parentName });
    return [user1, user2];
  },
};
```

Iterate over nested arrays:

```javascript
data = {
  name: 'CanonicalPO-POLine',
  source: 'CanonicalPO',
  target: 'POLine',
  transformer: function (srcObj) {
    var resultObjs = [];
    for (var i = 0; i < srcObj.orderLines.length; i++) {
      var line = srcObj.orderLines[i];
      var pol = POLine.make({
        id: 'POL' + line.id,
        quantity: line.quantity,
        purchaseOrder: { id: 'PO' + srcObj.id },
      });
      resultObjs.push(pol);
    }
    return resultObjs;
  },
};
```

### Q. Array Iteration (Dynamic Fields)

Iterate over dynamically named source fields:

```javascript
transformer: function (srcObj) {
  var resultObjs = [];
  // hoursPerDay comes from a field on the source/canonical type, declared with its default in the .c3typ
  for (var i = 0; i < srcObj.hoursPerDay; i++) {
    var measure = srcObj['measure_' + i];
    resultObjs.push(TestMeasurement.make({
      id: concat(srcObj.readingDate, '_', i),
      readingDate: srcObj.readingDate,
      measure: measure,
      readingType: 'HOURLY',
    }));
  }
  return resultObjs;
},
```

---

## Multi-Step Transforms

Chain transforms through intermediate Canonical types:

```
Source → Canonical (Step 1) → Target (Step 2)
```

**Step 1: Source → Canonical**

```javascript
// metadata/Transform/SourceData-DataCanonical.js
data = {
  name: 'SourceData-DataCanonical',
  source: 'SourceData',
  target: 'DataCanonical',
  projection: {
    id: id,
    name: rawName,
    startField: rawStartField,
  },
};
```

**Step 2: Canonical → Target**

```javascript
// metadata/Transform/DataCanonical-TargetEntity.js
data = {
  name: 'DataCanonical-TargetEntity',
  source: 'DataCanonical',
  target: 'TargetEntity',
  condition: startField == 'foo',
  projection: {
    id: id,
    name: name,
    endField: startField,
  },
};
```

The platform automatically chains transforms — no explicit wiring needed.

---

## JSON Format Transforms

Transforms can also be defined as JSON (alternative to JS). Projection values are strings containing expressions:

```json
{
  "name": "SourceAsset-Asset",
  "source": "SourceAsset",
  "target": "Asset",
  "projection": {
    "id": "serial_number",
    "serialNumber": "replace(serial_number, \"---\", \"-\")",
    "manufacturer": "manufacturer",
    "capacity": "capacity"
  }
}
```

**Note:** JSON format cannot use `transformer` (imperative functions). Use JS format for transformer-based transforms.

---

## Pattern Selection Quick Reference

| Need                          | Pattern                  | Example                            |
| ----------------------------- | ------------------------ | ---------------------------------- |
| Map field A → field B         | Simple mapping           | `targetField: sourceField`         |
| Create FK reference           | Nested object            | `parent: { id: sourceField }`      |
| Generate composite ID         | `concat()`               | `id: concat(a, '_', b)`            |
| Skip rows with nulls          | `condition` + `exists()` | `condition: exists(field)`         |
| Default values                | Ternary                  | `field: exists(x) ? x : 'default'` |
| Normalize case                | `upperCase`/`lowerCase`  | `email: lowerCase(email)`          |
| Hash-based ID                 | `md5(concat())`          | `id: md5(concat(f1, f2))`          |
| Multiple objects from one row | Transformer + loop       | Return array of `.make()`          |
| Complex string manipulation   | Transformer              | `.substring()`, `.replace()` in JS |
| Static constant value         | String literal           | `status: 'active'`                 |
