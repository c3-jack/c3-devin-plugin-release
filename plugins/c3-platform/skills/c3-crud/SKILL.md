---
name: c3-crud
description: "CRUD for C3 AI entity types: create, fetch, merge, remove, the Filter API, and pagination in Python and JavaScript."
---

# CRUD C3 Instructions

These guidelines cover Create, Read, Update, and Delete operations for **entity types** in the C3 AI Platform. They apply to both C3 type definitions (`.c3typ`) and implementations in Python (`.py`) and JavaScript (`.js`).

**Related Instructions:**

- For advanced service layer patterns, Python-specific patterns, and JavaScript-specific patterns, see `c3-backend-code`

## Basic Entity Type

### Entity Type Requirements

```c3typ
entity type AppUser {
  email: string
  status: string enum('Active','Inactive','Deleted')
  department: Department

  // Business Logic
  onboardNewUser: function(userData: json, workflowConfig: json): OnboardingResult py
}
```

## Create Operations

**ALWAYS use the builder pattern:** `c3.<Type>.make({fields}).create()` (Python)
or `<Type>.make({fields}).create()` (JavaScript). The `.make(...)` call
constructs an in-memory instance; `.create()` persists it.

`<Type>.create({fields})` called directly on the class with a dict argument
is **wrong** — it does not work. `.create()` must be called on an instance
produced by `.make({fields})`.

```python
# ✅ CORRECT — builder pattern
employee = c3.Employee.make({
    "name": name,
    "email": email,
    "department": department,
    "hireDate": c3.DateTime.now(),
}).create()

# ❌ WRONG — `.create({...})` directly on the class does not work
employee = c3.Employee.create({
    "name": name,
    ...
})
```

- **Creating new entities**

  ```python
  # Simple entity creation
  def createUser(cls, name, email, department):
      return c3.AppUser.make({
          "name": name,
          "email": email,
          "department": department,
          "status": "Active",
          "createdDate": c3.DateTime.now()
      }).create()

  # Creating with relationships — pass the handle directly, no need to `.get()`
  def createEmployeeWithLocation(cls, name, email, locationId):
      return c3.Employee.make({
          "name": name,
          "email": email,
          "location": c3.Location.forId(locationId),
          "hireDate": c3.DateTime.now()
      }).create()

  # Batch creation
  def createMultipleUsers(cls, userDataList):
      users = []
      for userData in userDataList:
          user = c3.AppUser.make(userData)
          users.append(user)
      return c3.AppUser.createBatch(users)
  ```

## Read Operations

## C3 Filter API Reference

The `Filter` type provides a builder pattern for constructing filter expressions. Use it instead of string filters for type safety and proper escaping.

### Comparison Operators

| Method            | Description                  | Example                          |
| ----------------- | ---------------------------- | -------------------------------- |
| `eq(name, value)` | Equality (`==`)              | `Filter.eq("status", "Active")`  |
| `ne(name, value)` | Not equal (`!=`)             | `Filter.ne("status", "Deleted")` |
| `lt(name, value)` | Less than (`<`)              | `Filter.lt("age", 30)`           |
| `le(name, value)` | Less than or equal (`<=`)    | `Filter.le("price", 100)`        |
| `gt(name, value)` | Greater than (`>`)           | `Filter.gt("count", 0)`          |
| `ge(name, value)` | Greater than or equal (`>=`) | `Filter.ge("rating", 4.5)`       |

### String Matching

| Method                            | Description                        | Example                                     |
| --------------------------------- | ---------------------------------- | ------------------------------------------- |
| `startsWith(name, value)`         | Prefix match                       | `Filter.startsWith("email", "admin")`       |
| `endsWith(name, value)`           | Suffix match                       | `Filter.endsWith("filename", ".pdf")`       |
| `contains(name, value)`           | Substring match (case-sensitive)   | `Filter.contains("description", "urgent")`  |
| `containsIgnoreCase(name, value)` | Substring match (case-insensitive) | `Filter.containsIgnoreCase("name", "john")` |

### Logical Operators

| Method              | Description | Example (Python)                               | Example (JavaScript)                        |
| ------------------- | ----------- | ---------------------------------------------- | ------------------------------------------- |
| `and()` or `and_()` | Logical AND | `c3.Filter.eq("a", 1).and_().eq("b", 2)`       | `Filter.eq("a", 1).and().eq("b", 2)`        |
| `or()`              | Logical OR  | `c3.Filter.eq("a", 1).or().eq("a", 2)`         | `Filter.eq("a", 1).or().eq("a", 2)`         |
| `not()`             | Logical NOT | `c3.Filter.not().contains("name", "Deleted")` | `Filter.not().contains("name", "Deleted")` |
| `ne()`              | NOT EQUAL   | `c3.Filter.ne("id", "user1")`                  | `Filter.ne("id", "user1")`                   |

**Note:** In Python, use `and_()` instead of `and()` because `and` is a reserved keyword. In JavaScript, use `and()`.

### Advanced Filtering

| Method                     | Description                | Example                                          |
| -------------------------- | -------------------------- | ------------------------------------------------ |
| `exists(name)`             | Check if field is not null | `Filter.exists("email")`                         |
| `intersects(name, values)` | Match any value in array   | `Filter.intersects("category", ["A", "B", "C"])` |

### Filter Examples

**Python:**

```python
# Simple equality
c3.Filter.eq("status", "Active")

# Multiple conditions with AND
c3.Filter.eq("status", "Active").and_(c3.Filter.gt("score", 80))

# String matching
c3.Filter.contains("description", "urgent").and_(c3.Filter.startsWith("title", "ALERT"))

# Match multiple values (OR)
c3.Filter.intersects("category", ["Sales", "Marketing", "Support"])

# Date range
c3.Filter.ge("createdDate", start_date).and_(c3.Filter.le("createdDate", end_date))

# Complex nested conditions
filter_obj = c3.Filter.eq("status", "Active")
if department_id:
    filter_obj = filter_obj.and_(c3.Filter.eq("department", department_id))
if min_score:
    filter_obj = filter_obj.and_(c3.Filter.ge("score", min_score))
```

**JavaScript:**

```javascript
// Simple equality
Filter.eq('status', 'Active');

// Multiple conditions with AND
Filter.eq('status', 'Active').and().gt('score', 80);

// String matching
Filter.contains('description', 'urgent').and().startsWith('title', 'ALERT');

// Match multiple values (OR)
Filter.intersects('category', ['Sales', 'Marketing', 'Support']);

// Date range
Filter.ge('createdDate', startDate).and().le('createdDate', endDate);

// Complex nested conditions
var filter = Filter.eq('status', 'Active');
if (departmentId) {
  filter = filter.and().eq('department', departmentId);
}
if (minScore) {
  filter = filter.and().ge('score', minScore);
}
```

## Pagination Best Practices

**Always use pagination** when fetching data, especially for external data sources or large datasets.

### Pagination Parameters

- **`limit`**: Maximum number of records to return (use `50` or `100` as default, never use `-1` when doing pagination)
- **`offset`**: Number of records to skip (for page-based navigation)
- **`order`**: Sort order (e.g., `"ascending(name)"`, `"descending(createdDate)"`)

### Pagination Examples

**Python:**

```python
# Paginated fetch
def getUsers(cls, limit, offset):
    return c3.AppUser.fetch({
        "limit": limit,
        "offset": offset,
        "include": "this",
        "order": "ascending(name)"
    })

# With filters
def getActiveUsers(cls, limit, offset, status):
    return c3.AppUser.fetch({
        "limit": limit,
        "offset": offset,
        "filter": c3.Filter.eq("status", status),
        "include": "this",
        "order": "descending(createdDate)"
    })
```

Do not default `limit`, `offset`, or `status` in the function body (`limit or 50`) or signature. Declare defaults on the `.c3typ` field or method declaration and let callers omit them.

**JavaScript:**

```javascript
// Paginated fetch
function getUsers(limit, offset) {
  return AppUser.fetch({
    limit: limit,
    offset: offset,
    include: 'this',
    order: 'ascending(name)',
  });
}

// With filters
function getActiveUsers(limit, offset, status) {
  return AppUser.fetch({
    limit: limit,
    offset: offset,
    filter: Filter.eq('status', status),
    include: 'this',
    order: 'descending(createdDate)',
  });
}
```

### Fetch Response Structure

Both Python and JavaScript `fetch()` calls return an object with:

- **`objs`**: Array of fetched objects
- **`count`**: Number of objects in this response. It is not the total across pages; use `fetchCount` for the total.

```python
response = c3.AppUser.fetch({"limit": 50, "offset": 0})
users = response.objs       # List of AppUser objects
total = c3.AppUser.fetchCount()  # Total matching records, independent of limit/offset
```

```javascript
var response = AppUser.fetch({ limit: 50, offset: 0 });
var users = response.objs; // Array of AppUser objects
var total = AppUser.fetchCount(); // Total matching records, independent of limit/offset
```

### Fetching Counts

Use the `fetchCount` method to efficiently retrieve the number of records matching a filter without retrieving the objects themselves.

**Python:**

```python
# Get total count of all users
count = c3.AppUser.fetchCount()

# Get count of matching records
active_count = c3.AppUser.fetchCount({"filter": c3.Filter.eq("status", "Active")})
```

**JavaScript:**

```javascript
// Get total count of all users
var count = AppUser.fetchCount();

// Get count of matching records
var activeCount = AppUser.fetchCount({ filter: Filter.eq('status', 'Active') });
```

## Read Operations - Fetch Examples

- **Fetch single by ID**

```python
# Retrieve one object with all fields. Object fields must be included with fieldName.this
c3.WindTurbine.forId(turbineId).get('this, sensors.this')

# Retrieve specific fields only
c3.WindTurbine.forId(turbineId).get('location, speed, site.this')
```

```javascript
// JavaScript: forId(id).get(include)
WindTurbine.forId(turbineId).get('this, sensors.this');
```

- **Fetch specific fields and relationships**

  ```python
  # Retrieve nested relationships using dot notation
  def getUserCountry(cls, userId):
      user = c3.AppUser.forId(userId).get('employee.location.country')
      return user.employee.location.country if user.employee else None

  # Retrieve collections with specific fields
  def getUserProjects(cls, userId):
      return c3.AppUser.forId(userId).get('projects.this,projects.manager.name')
  ```

- **Fetch multiple entities with filtering**

  ```python
  # Basic fetch all
  def getAllUsers(cls):
      return c3.AppUser.fetch({"limit": -1}).objs

  # Filtered fetch with date ranges
  def getUsersInDateRange(cls, start, end, limit):
      return c3.AppUser.fetch({
          "limit": limit,
          "include": "this,department.this",
          "filter": c3.Filter.ge("createdDate", start)
                    .and_(c3.Filter.le("createdDate", end)),
          "order": "descending(createdDate)"
      }).objs

  # Complex filtering
  def getActiveUsersInDepartment(cls, departmentId, limit):
      return c3.AppUser.fetch({
          "limit": limit,
          "include": "this,department.this",
          "filter": c3.Filter.eq("department", departmentId)
                    .and_(c3.Filter.eq("status", "Active")),
          "order": "ascending(name)"
      }).objs

  # Search with contains filter
  def searchUsersByName(cls, searchTerm):
      return c3.AppUser.fetch({
          "filter": c3.Filter.contains("name", searchTerm),
          "include": "this",
          "order": "ascending(name)"
      }).objs
  ```

- **Count and streaming operations**

  ```python
  # Count entities matching criteria
  def getActiveUserCount(cls):
      return c3.AppUser.fetchCount({"filter": c3.Filter.eq("status", "Active")})

  # Stream large datasets efficiently (Python)
  def processAllUsers(cls):
      for user in c3.AppUser.fetchObjStream({"include": "this"}):
          cls.processUser(user)
  ```

  `processUser` is declared on the type in the `.c3typ` (as `private function` if internal), not as a file-private helper.

  ```javascript
  // Count entities matching criteria
  function getActiveUserCount() {
    return AppUser.fetchCount({ filter: Filter.eq('status', 'Active') });
  }

  // Stream large datasets efficiently (JavaScript)
  function processAllUsers() {
    AppUser.fetchObjStream({ include: 'this' }).each((user) => {
      // Process each user individually
    });
  }
  ```

**See "Pagination Best Practices" section above for proper pagination patterns.**

## Update Operations

**ALWAYS persist with one `Type.make({id, ...fields}).merge({"mergeInclude": "a, b"})`.**
`mergeInclude` lists exactly the fields to write, so a field you list is overwritten (including with null) and a field you leave out is untouched. No DB read is needed when you already know the new values. Use `withField` only for in-memory edits you do not persist.

Calling `.create()` on an existing instance will fail; use `.merge()` (partial update), or `.upsert()` only when you explicitly want create-or-update semantics. Call `.get(include)` only when you need to read existing fields first (e.g. to inspect a collection before deciding what to write), and pass the include spec you need (`.get("this, tasks.this")`).

```python
# ✅ CORRECT — no DB read needed
return c3.Ticket.make({
    "id": ticketId,
    "status": "Resolved",
    "resolvedDate": c3.DateTime.now()
}).merge({"mergeInclude": "status, resolvedDate"})

# ✅ CORRECT — read first because the logic depends on existing fields
ticket = c3.Ticket.forId(ticketId).get("this, assignee.this")
if ticket.assignee is None:
    return ticket  # skip — nothing to resolve
return c3.Ticket.make({"id": ticketId, "status": "Resolved"}).merge({"mergeInclude": "status"})

# ❌ WRONG — `.create()` is for new entities, not updates
c3.Ticket.make({"id": ticketId, "status": "Resolved"}).create()

# ❌ WRONG — withField chains are for in-memory edits, not persistence
c3.Ticket.forId(ticketId).withField("status", "Resolved").merge()
```

- **Single field updates**

  ```python
  def updateUserStatus(cls, userId, newStatus):
      return c3.AppUser.make({"id": userId, "status": newStatus}).merge({"mergeInclude": "status"})

  # Update several fields: pass only the fields being changed
  def updateUserInfo(cls, userId, fields):
      return c3.AppUser.make(dict(fields, id=userId)).merge({"mergeInclude": ", ".join(fields.keys())})
  ```

- **Relationship updates**

  ```python
  def assignUserToDepartment(cls, userId, departmentId):
      return c3.AppUser.make({
          "id": userId,
          "department": c3.Department.forId(departmentId)
      }).merge({"mergeInclude": "department"})

  # Add to collections: read the current ids, then write the full list back
  def addUserToProject(cls, userId, projectId):
      user = c3.AppUser.forId(userId).get("this, projects.this")
      projectIds = [p.id for p in (user.projects or [])]
      if projectId in projectIds:
          return user
      projects = [c3.Project.forId(i) for i in projectIds + [projectId]]
      return c3.AppUser.make({"id": userId, "projects": projects}).merge({"mergeInclude": "projects"})

  # Remove from collections
  def removeUserFromProject(cls, userId, projectId):
      user = c3.AppUser.forId(userId).get("this, projects.this")
      projects = [c3.Project.forId(p.id) for p in (user.projects or []) if p.id != projectId]
      return c3.AppUser.make({"id": userId, "projects": projects}).merge({"mergeInclude": "projects"})
  ```

- **Batch updates**

  ```python
  def updateMultipleUserStatus(cls, userIds, newStatus):
      users = [c3.AppUser.make({"id": userId, "status": newStatus}) for userId in userIds]
      return c3.AppUser.mergeBatch(users, {"mergeInclude": "status"})

  def deactivateInactiveUsers(cls, cutoffDate):
      inactive = c3.AppUser.fetchObjStream({
          "filter": c3.Filter.lt("lastLoginDate", cutoffDate)
                    .and_(c3.Filter.eq("status", "Active")),
          "include": "id"
      })
      users = [c3.AppUser.make({"id": u.id, "status": "Inactive"}) for u in inactive]
      return c3.AppUser.mergeBatch(users, {"mergeInclude": "status"})
  ```

## Delete Operations

- **Single entity deletion**

```python
# Soft delete (recommended) — mark as deleted (no DB read needed)
c3.WindTurbine.make({
    "id": turbineId,
    "status": "Deleted",
    "deletedDate": c3.DateTime.now()
}).merge({"mergeInclude": "status, deletedDate"})

# Hard delete (use with caution)
c3.WindTurbine.forId(turbineId).remove()

# Conditional deletion — `.get("this, projects.this")` IS needed
# because we read `projects` to decide whether to remove.
user = c3.AppUser.forId(userId).get("this, projects.this")
if not user.projects or len(user.projects) == 0:
    user.remove()
```

## Merge (partial update)

```python
c3.LightBulb.make({"id": bulbId, "temperature": 75.0}).merge({"mergeInclude": "temperature"})
```

- **Batch Delete**

```python
# Batch delete
c3.AppUser.removeBatch(listOfUserObjects)
```

## Best Practices

1. **Always use appropriate include clauses** to fetch only needed data
2. **Handle null/empty cases** gracefully in your implementations
3. **Use pagination** for large datasets to avoid memory issues
4. **Validate inputs** before performing operations
5. **Use soft deletes** instead of hard deletes when possible
6. **Test edge cases** like empty collections, missing relationships
7. **Use batch operations** for better performance when working with multiple entities
8. **Always handle exceptions** appropriately and provide meaningful error messages
9. **Use descriptive method names** that clearly indicate the operation being performed
10. **Use the platform logger** (`C3.logger`), never `console.log` or `print`

## Logging

Use the platform logger (`C3.logger` / `Logger.for` in tests) with `{}` format strings, never string concatenation, and never `print`/`console.log`.

## Important Notes

- When calling any CRUD method of any `<TypeName>`, make sure `<TypeName>.c3typ` exists and it is an entity type.
- Otherwise, there will be an error!
- Write types and implementations directly and build them with `c3 sync`
- Always test your CRUD operations with appropriate unit tests
