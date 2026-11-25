---
description: "Apply when working on C3 files matching **/src/external/**. C3 AI Data Fusion — external data sources in src/external/"
trigger: model_decision
---
> Applies to C3 AI packages (identified by a `*.c3pkg.json` at the package root). Ignore in non-C3 projects.

# C3 AI Data Fusion Instructions

These instructions guide the integration and usage of external data sources in C3 AI applications. Use this when connecting to external systems like HubSpot, Jira, Snowflake, Databricks, or other third-party data sources.

**For CRUD operations, filtering, and pagination, use the c3-crud skill.**

## Overview

Data Fusion enables seamless integration with external systems through the C3 AI platform. The typical workflow involves:

1. **Configure the connection** using the Data Fusion UI in AI Studio (no-code tooling)
2. **Use the generated external types** in your application code
3. **Update application logic** to use the external data source instead of synthetic/seed data

## Finding External Data Sources

When a user asks you to integrate or use an external data source:

1. **Locate the external type definition** under the `src/external/` folder
2. **Identify the relevant type** that corresponds to the external system (e.g., `HubspotTicket`, `JiraIssue`, `SnowflakeData`)
3. **Review the type structure** to understand available fields, data types, and relationships

```
# Example structure
src/
  external/
    HubspotHubSpotV3Tickets.c3typ    # External system collection type
    JiraIssues.c3typ                  # External Jira data
    SnowflakeCustomers.c3typ          # External Snowflake table
```

## Integration Patterns

### 1. Direct Use of External Types

The primary pattern is to **use external types directly** in your application without creating intermediate types or transformations.

#### Backend API Implementation

Defaults belong in the `.c3typ` declaration, not the implementation (syntax UNVERIFIED on a live SNE):

```c3typ
getTickets: function(limit: int = 50, offset: int = 0): [HubspotHubSpotV3Tickets] py
getOpenTickets: function(status: string = "OPEN"): [HubspotHubSpotV3Tickets] py
```

```python
# CORRECT: Query external type directly
def getTickets(cls, limit, offset):
    return c3.HubspotHubSpotV3Tickets.fetch({
        "limit": limit,
        "offset": offset,
        "include": "this",
        "order": "descending(hs_createdate)"
    }).objs

# CORRECT: Filter external data
def getOpenTickets(cls, status):
    return c3.HubspotHubSpotV3Tickets.fetch({
        "include": "this",
        "filter": c3.Filter.eq("hs_ticket_status", status)
    }).objs

# CORRECT: Get single external record
def getTicketById(cls, ticketId):
    return c3.HubspotHubSpotV3Tickets.forId(ticketId).get("this")
```

#### Frontend Integration

```typescript
// CORRECT: Never interpolate user input into a filter string. Pass it as an
// argument to a backend method that builds the filter with Filter.eq.
const fetchOpenTickets = async (status: string) => {
  return await c3Action('HubspotHubSpotV3Tickets', 'getOpenTickets', [status]);
};

// CORRECT: Get single external record through the backend method
const getTicket = async (ticketId: string) => {
  return await c3Action('HubspotHubSpotV3Tickets', 'getTicketById', [ticketId]);
};

// CORRECT: Paginated fetch with no filter
const fetchTickets = async (limit: number, offset: number) => {
  const response = await c3Action('HubspotHubSpotV3Tickets', 'fetch', {
    limit,
    offset,
    include: 'this',
  });
  return { objs: response.objs, count: response.count };
};
```

### 2. Updating Existing Code

When migrating from synthetic/seed data to external data sources:

#### Step 1: Identify All Data Touch Points

Review all files that reference the old type:

- **Backend implementations** (`.py`, `.js` files)
- **Frontend components** (`.tsx`, `.ts` files)
- **Type definitions** (`.c3typ` files)
- **Seed data** (`.json` files)

#### Step 2: Update Backend Logic

```python
# BEFORE: Using synthetic data type
def getAllOrders(cls):
    return c3.Order.fetch({"limit": -1, "include": "this"}).objs

# AFTER: Using external data source
def getAllOrders(cls):
    return c3.SalesforceOrders.fetch({
        "limit": -1,
        "include": "this"
    }).objs
```

#### Step 3: Update Frontend References

```typescript
# BEFORE: Using synthetic data interface
interface Order {
  id: string;
  status: 'Pending' | 'Shipped' | 'Delivered';  // Assumed enum
  customerName: string;
}

# AFTER: Using external data structure
interface SalesforceOrder {
  id: string;
  Status__c: string;  // Actual Salesforce field
  Account_Name__c: string;  // Actual field name from external system
  # Add all actual fields from external source
}

# Update API calls
const orders = await c3Action('SalesforceOrders', 'fetch', { limit: 50, offset: 0 });
```

#### Step 4: Review Data Format Assumptions

⚠️ **CRITICAL**: Revisit all assumptions made based on synthetic data:

- **Enum values**: External data may have different status values than your test data
- **Field names**: External systems often use different naming conventions (e.g., `snake_case`, `PascalCase`, custom prefixes)
- **Data types**: Dates, numbers, and booleans may be formatted differently
- **Null handling**: External data may have more null/missing values
- **Relationships**: External systems may structure relationships differently

```python
# BEFORE: Assumed enum based on seed data
if order.status == "Pending":
    # ...

# AFTER: Check actual external values
# Review external type definition first!
if order.Status__c == "NEW" or order.Status__c == "OPEN":
    # Use actual status values from external system
```

## Data Fetching with External Sources

### Always Use Pagination

⚠️ **Never fetch all external data at once**. Always use pagination with `limit` and `offset`.

**See the c3-crud skill for complete pagination and filtering patterns.**

```python
# CORRECT: Paginated fetching of external data (limit/offset defaults declared in the .c3typ)
def getTickets(cls, limit, offset):
    return c3.HubspotHubSpotV3Tickets.fetch({
        "limit": limit,
        "offset": offset,
        "include": "this",
        "order": "descending(hs_createdate)"
    })
```

```javascript
// CORRECT: Paginated fetching of external data
function getTickets(limit, offset) {
  return HubspotHubSpotV3Tickets.fetch({
    limit: limit,
    offset: offset,
    include: 'this',
    order: 'descending(hs_createdate)',
  });
}
```

### Apply Filters for External Data

**See the c3-crud skill for the complete Filter API reference.**

```python
# Python: Filter external data
def getFilteredTickets(cls, startDate, endDate, status):
    filter_obj = c3.Filter.ge("hs_createdate", startDate).and_(
        c3.Filter.le("hs_createdate", endDate)
    )
    if status:
        filter_obj = filter_obj.and_(c3.Filter.eq("hs_ticket_status", status))

    return c3.HubspotHubSpotV3Tickets.fetch({
        "limit": 100,
        "offset": 0,
        "include": "this",
        "filter": filter_obj
    }).objs
```

```javascript
// JavaScript: Filter external data
function getFilteredTickets(startDate, endDate, status) {
  var filter = Filter.ge('hs_createdate', startDate).and().le('hs_createdate', endDate);

  if (status) {
    filter = filter.and().eq('hs_ticket_status', status);
  }

  return HubspotHubSpotV3Tickets.fetch({
    limit: 100,
    offset: 0,
    include: 'this',
    filter: filter,
  }).objs;
}
```

## Common Integration Scenarios

### Scenario 1: Replacing Synthetic Types

When you've built features using synthetic data and now have an external source:

1. **Keep the interface consistent** in your frontend (if possible)
2. **Update backend methods** to query external types
3. **Map field names** if external schema differs
4. **Update TypeScript interfaces** to match external data structure

```python
# Wrapper method to maintain API consistency
# limit/offset defaults are declared in the .c3typ; buildFilter is a declared
# type method (filters: map<string, string>) returning a Filter built with Filter.eq
def getTickets(cls, limit, offset, filters):
    fetch_spec = {
        "limit": limit,
        "offset": offset,
        "include": "this"
    }

    if filters:
        fetch_spec["filter"] = cls.buildFilter(filters)

    return c3.HubspotHubSpotV3Tickets.fetch(fetch_spec).objs
```

### Scenario 2: Joining External with Internal Data

When combining external data with internal C3 types:

```python
def enrichTicketWithInternalData(cls, ticketId):
    # Fetch from external source
    external_ticket = c3.HubspotHubSpotV3Tickets.forId(ticketId).get("this")

    # Enrich with internal data
    internal_user = c3.User.fetch({
        "filter": c3.Filter.eq("email", external_ticket.hs_contact_email),
        "limit": 1
    }).objs

    return {
        "ticket": external_ticket,
        "user": internal_user[0] if internal_user else None
    }
```

### Scenario 3: Caching External Data

For frequently accessed external data, consider caching:

```python
def syncExternalDataToCache(cls, pageSize):
    """
    Sync external data to an internal cache type. Idempotent: the cache id is
    the external id, so a re-run merges onto the same rows. Pages through all
    records instead of reading a fixed first page.
    """
    offset = 0
    synced = 0
    while True:
        page = c3.ExternalType.fetch({
            "limit": pageSize,
            "offset": offset,
            "include": "this"
        }).objs
        if not page:
            break

        cached_records = [
            c3.CachedExternalData.make({
                "id": record.id,
                "data": record,
                "last_synced": c3.DateTime.now()
            })
            for record in page
        ]
        c3.CachedExternalData.mergeBatch(cached_records)
        synced += len(cached_records)
        offset += pageSize

    return synced
```

## Field Name Mapping

External systems often use different naming conventions. Be aware of common patterns:

| System     | Convention       | Example                 |
| ---------- | ---------------- | ----------------------- |
| HubSpot    | `hs_` prefix     | `hs_ticket_status`      |
| Salesforce | `__c` suffix     | `Custom_Field__c`       |
| Jira       | camelCase        | `issueKey`, `statusId`  |
| Snowflake  | UPPER_SNAKE_CASE | `CUSTOMER_ID`           |
| Databricks | snake_case       | `user_id`, `created_at` |

Always refer to the external type definition in `src/external/` for the exact field names.

## Error Handling

External data sources can have connectivity issues. Implement proper error handling:

```python
def getExternalDataSafely(cls, recordId):
    try:
        return c3.ExternalType.forId(recordId).get("this")
    except Exception as e:
        C3.logger("ExternalFetch").error("External fetch failed for {}: {}", recordId, e)
        return None
```

```typescript
// Frontend error handling
const fetchExternalData = async () => {
  try {
    const data = await c3Action('ExternalType', 'fetch', { limit: 50, offset: 0 });
    return data;
  } catch (error) {
    // Show user-friendly error message
    throw new Error('Unable to connect to external data source. Please try again later.');
  }
};
```

## Testing with External Data

When testing code that uses external data:

1. **Use small datasets** in development
2. **Implement proper pagination** from the start
3. **Test with actual field names** from external system
4. **Handle edge cases** like missing data, null values
5. **Test connectivity failures** and timeout scenarios

## Checklist for External Data Integration

When integrating an external data source, verify:

- [ ] External type exists in `src/external/` folder
- [ ] All backend methods use the external type (not synthetic types)
- [ ] Frontend interfaces match external data structure
- [ ] Pagination is implemented (limit + offset)
- [ ] Field names match external system conventions
- [ ] Error handling is in place
- [ ] Data format assumptions are updated (enums, types, etc.)
- [ ] Filters are applied to reduce data transfer
- [ ] No `limit: -1` unless you truly want all objects! This is dangerous!
- [ ] TypeScript interfaces updated to match external schema

## Common Mistakes to Avoid

**For complete CRUD best practices, use the c3-crud skill.**

❌ **Fetching all data without pagination**

```python
# Wrong
c3.ExternalType.fetch({"limit": -1})  # Never use -1 for external data!
```

❌ **Using synthetic data field names**

```python
# Wrong - assumes synthetic enum
if ticket.status == "Open"

# Correct - uses actual external field
if ticket.hs_ticket_status == "OPEN"
```

❌ **Not handling null values**

```python
# Wrong - may fail if field is null
name = customer.firstName.upper()

# Correct - safe null handling
name = customer.firstName.upper() if customer.firstName else "Unknown"
```

❌ **Ignoring external naming conventions**

```typescript
# Wrong - assumes camelCase
interface Ticket { createdDate: string; }

# Correct - uses actual field name
interface HubspotTicket { hs_createdate: string; }
```

## Summary

The key principle for Data Fusion integration is **direct usage of external types**:

1. Find the external type in `src/external/`
2. Update all backend and frontend code to use the external type
3. Implement pagination (always use `limit` and `offset`)
4. Update field names and data format assumptions
5. Handle errors gracefully
6. Test with actual external data
   For configuration and initial setup, users should use the Data Fusion UI in AI Studio. Once configured, follow these instructions to integrate the external data source into your application code.
