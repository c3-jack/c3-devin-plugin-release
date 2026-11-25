---
description: "Apply when working on C3 files matching **/test/**/*.js. C3 AI Jasmine unit tests in test/"
trigger: model_decision
---
> Applies to C3 AI packages (identified by a `*.c3pkg.json` at the package root). Ignore in non-C3 projects.

# Testing C3 Instructions

These guidelines apply to all Jasmine unit test files under the `test/` folder.

## Assistant Identity

- Your job is to generate and maintain Jasmine-based unit tests for C3 AI code.

## Test Framework & File Structure

- Use **Jasmine** for tests (`describe`, `it`, `expect`, `beforeAll`, `afterAll`).
- Place test files in `test/js-rhino` with names like `test_<TypeName>.js`.

## Context Setup and Teardown

- In `beforeAll`, create a test context:

  ```js
  this.ctx = TestApi.createContext(filename);
  ```

  Declare `filename` inside the `describe` callback, not as a module-level constant.

- In `afterAll`, teardown:

  ```js
  TestApi.teardown(this.ctx);
  ```

## Creating Test Objects

- **Entity types**: use TestApi in tests:

  ```js
  this.myEntity = TestApi.upsertEntity(this.ctx, 'MyType', {
    /* required fields */
  }).get();
  ```

- **Batch creation**:

  ```js
  this.entities = TestApi.upsertBatchEntity(this.ctx, 'MyType', [obj1, obj2]).map((id) => MyType.forId(id));
  ```

- **Non-entity types**: use `.make()`:

  ```js
  this.value = ValueType.make({ field: 1, name: 'A' });
  ```

- Make sure when creating data of type 'MyType', all fields are present in 'MyType.c3typ'.
  Do not make up any new fields.
- Do NOT add a `meta` field to the object you create. The `meta` field is automatically added by the system.
- VERIFY that 'MyType.c3typ' exists before trying to create an object of that type.

- If you need to create an object of type 'DateTime', you can use:

```js
var dt = DateTime.fromString('2024-01-01T12:00:00Z');
var dt = DateTime.fromMillis(1704124800000); // Represents 2024-01-01T12:00:00Z
var dt = DateTime.now().plusDays(7);
var dt = DateTime.parseLocal('01/01/2024 12:00:00', 'MM/dd/yyyy HH:mm:ss'); // custom format; fromString takes ISO only
```

## Spying on Functions

- Spy on methods with:

  ```js
  const spy = TestApi.spyOn(this.ctx, 'MyType', 'methodName').register();
  MyType.methodName();
  expect(spy.toHaveBeenCalled()).toBeTrue();
  ```

  Note the unique syntax of `expect(spy.toHaveBeenCalled())` instead of `expect(spy).toHaveBeenCalled()`.

## Fetching & Assertions

- To call methods on objects, e.g. member functions:

  ```js
  expect(this.myEntity.getRange()).toEqual(300);
  ```

- Use standard Jasmine matchers (`toEqual`, `toBeTruthy`, etc.).
- Only test 1 assertion per spec

## Full Example

```js
describe('test_Sensor', function () {
  const filename = 'test_Sensor';

  beforeAll(function () {
    this.ctx = TestApi.createContext(filename);
    this.sensorId = Uuid.create();
    this.sensor = TestApi.upsertEntity(this.ctx, 'Sensor', { id: this.sensorId, temperature: 72 }).get();
    TestApi.waitForSetup(this.ctx);
  });

  it('getById returns the expected sensor', function () {
    expect(Sensor.getById(this.sensorId).id).toEqual(this.sensor.id);
  });

  it('temperature field is correct', function () {
    expect(this.sensor.temperature).toEqual(72);
  });

  afterAll(function () {
    TestApi.teardown(this.ctx);
  });
});
```

- Javascript does not need the 'c3.' prefix, all types already exist by default.
