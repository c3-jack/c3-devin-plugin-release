# Testing C3 Instructions — pytest (Python)

Use this guide whenever you add or edit Python-based tests in the `test/` tree.

## File & Folder Conventions

| Purpose                          | Path / Name                                     | Notes                                                                                                     |
| -------------------------------- | ----------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| Shared fixtures & helpers        | `test/conftest.py` _(optional but recommended)_ | Holds reusable fixtures such as the TestApi context. |
| Per-feature / per-type test file | `test/<action-requirement>/test_<TypeName>.py` <br>or `*_test.py` | One file per logical unit (a type or an API).                           |

**Discovery:** pytest automatically collects anything named `test_*.py` or `*_test.py` (and functions/classes inside beginning with `test`).

## Action Requirements

The test directory name must match the runtime needed. Append `-server` for server-side only tests.

| Directory           | Engine          | Description                                           |
| ------------------- | --------------- | ----------------------------------------------------- |
| `py-ml-server`      | Python ML       | ML/analytics Python tests (common for app developers) |
| `py-jep-server`     | Jep             | Jep runtime, server-side                              |
| `py-py4j-server`    | Py4j            | Py4j runtime, server-side                             |
| `py-llm_312-server` | Python 3.12 LLM | GenAI/LLM tests                                       |

## Header Boilerplate

Every pytest file should start with this stub to satisfy static type checkers while staying runtime-safe:

```python
from typing import TYPE_CHECKING
import pytest

if TYPE_CHECKING:          # keeps editors quiet; has no runtime cost
    c3 = {}                # "fake-import" of the platform namespace
```

## conftest.py: TestApi Lifecycle Fixture

`conftest.py` is optional. Entity setup and cleanup go through `TestApi` so everything the test creates is tracked and removed by `teardown`. Requires `testtools` in the package's c3pkg.json dependencies (see SKILL.md).

```python
# test/conftest.py
from typing import TYPE_CHECKING
import pytest

if TYPE_CHECKING:
    c3 = {}


@pytest.fixture(scope="module")
def ctx(request):
    context = c3.TestApi.createContext(request.module.__name__)
    yield context
    c3.TestApi.teardown(context)
```

## Per-Type Test Template

```python
# test/py-ml-server/test_MyEntity.py
from typing import TYPE_CHECKING
import uuid
import pytest

if TYPE_CHECKING:
    c3 = {}


@pytest.fixture(scope="module")
def entity_ids(ctx):
    # Generated names, never hardcoded ids; the platform assigns the ids.
    objs = [c3.MyEntity(name="test-" + uuid.uuid4().hex) for _ in range(2)]
    ids = c3.TestApi.createBatchEntity(ctx, c3.MyEntity, objs)
    c3.TestApi.waitForSetup(ctx)
    return ids


def test_created_entities_persist(entity_ids):
    # Assert only on rows this test created, never table-wide counts.
    for entity_id in entity_ids:
        assert c3.MyEntity.forId(entity_id).get() is not None


def test_range_is_positive(entity_ids):
    assert c3.MyEntity.forId(entity_ids[0]).get().getRange() > 0
```

Notes:

- `ctx` is created once per module and `TestApi.teardown(ctx)` removes everything tracked after the last test.
- Call `waitForSetup` right after creating entities.
- Do not define helper functions with leading underscores or module-level constants; put shared setup in fixtures.

## Tips

- **Data Creation**: use `c3.TestApi.createEntity` / `createBatchEntity` for persistent entities (never raw `create`/`upsert`/`removeAll`), or `.make()` for in-memory value types.
- **Dates**: create with `c3.DateTime.fromString("2025-01-01T12:00Z")`.
- **Numeric Checks**: use `numpy.isclose` / `allclose` for floats.
- **Expected Errors**: wrap with `pytest.raises(ExpectedError): …`.
- **Parametrization**: cover multiple inputs concisely:

```python
@pytest.mark.parametrize("bad_id", ["", None, "!!!"])
def test_invalid_ids_raise(bad_id):
    with pytest.raises(c3.ServiceException):
        c3.User.forId(bad_id)
```

## Best Practices

- Use fixtures (`@pytest.fixture`) with `yield` + `TestApi.teardown(ctx)` for test lifecycle.
- Use `scope="module"` fixtures for expensive setup shared across tests in a file.
- Use `pytest.raises(ExceptionType)` for expected error assertions.
- Use `@pytest.mark.parametrize` to cover multiple inputs concisely.
- Use `numpy.isclose` / `allclose` for floating-point comparisons.
- Create persistent data only through `TestApi` so teardown removes it; assert only on rows the test created.

## Completion Checklist

- [ ] File is at `test/{action-requirement}/test_{name}.py` (e.g. `test/py-ml-server/test_MyType.py`)
- [ ] File includes the `TYPE_CHECKING` stub header
- [ ] Test uses a fixture that calls `TestApi.createContext` and `TestApi.teardown(ctx)` (no module-level globals or underscore helpers)
- [ ] Entities are created via `TestApi.createBatchEntity`/`createEntity` with generated values, followed by `waitForSetup`
- [ ] Numeric tolerances used where floating point math is involved
