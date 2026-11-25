---
name: c3-testapi
description: Use when writing or changing Jasmine tests (TestApi fixtures) for C3 backend methods.
---
Tests go in test/js-rhino/test_<Name>.js. Create fixtures with TestApi, assert on the real fetched shape, and assert only on the fixtures this test created (other rows may exist). Use unique ids prefixed test_<name>_.

A test that runs a job which replaces or deletes a whole result set (refresh, rollup, snapshot) also wipes rows other people rely on. Make it write only rows derived from the fixtures it created, or run it on an app you created for this branch, never on a shared app.

Before writing the test, make sure c3pkg.json has `"testtools": "<server MAJOR.MINOR>"` (e.g. `"8.11"`) in `dependencies` and add it if not; without it every test fails with `TestApi is not defined`.

```js
var filename = 'test_BookWithLoans';
var ctx;
var bookId = 'test_bookwithloans_book';
var loanId = 'test_bookwithloans_loan';

describe(filename, function () {
  beforeAll(function () {
    ctx = TestApi.createContext(filename);
    // loans is a foreign-key collection (Library.Loan.book): create the Book first, then the Loan pointing at it
    TestApi.createBatchEntity(ctx, 'Library.Book', [{ id: bookId, title: 'Test Book' }]);
    TestApi.createBatchEntity(ctx, 'Library.Loan', [{ id: loanId, book: { id: bookId } }]);
    TestApi.waitForSetup(ctx, null, 1, 120);
  });

  afterAll(function () {
    TestApi.teardown(ctx);
  });

  it('returns the book with loans populated', function () {
    var result = Library.Book.getBookWithLoans(bookId);
    expect(result.loans.length).toEqual(1);
    var fetched = Library.Book.fetch({ filter: Filter.eq('id', bookId), include: 'this, loans.id' }).objs[0];
    expect(fetched.loans.length).toEqual(1);
  });

  it('returns null for an unknown id', function () {
    expect(Library.Book.getBookWithLoans('does_not_exist')).toBeFalsy();
  });
});
```
