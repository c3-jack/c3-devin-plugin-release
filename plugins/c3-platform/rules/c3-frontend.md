---
description: "Apply when working on C3 files matching **/react/**/*.ts and *.tsx. C3 AI React frontend — build/lint, c3Action, Kendo+Tailwind"
trigger: model_decision
---
> Applies to C3 AI packages (identified by a `*.c3pkg.json` at the package root). Ignore in non-C3 projects.

# Frontend C3 Instructions

This file defines the guidelines and rules for generating and modifying React frontend code in the C3 AI platform. These instructions are automatically applied to all `.tsx` and `.ts` files.

## ⚠️ CRITICAL: Build Validation Required

**MANDATORY AFTER EVERY CHANGE:**

- ✅ **ALWAYS** run `npm run build` after making ANY changes to `.tsx`, `.ts`, or React files
- ✅ **ALWAYS** run `npm run lint` to ensure code quality standards
- ✅ The build MUST succeed before considering your work complete
- ✅ If build/lint fails, immediately fix ALL errors before proceeding
- ❌ **NEVER** leave uncommitted changes without validating the build passes

## ⛔ Forbidden Files

**DO NOT CREATE THESE FILES:**

- ❌ README.md files in C3 packages - they are not part of the C3 package structure
- ❌ Documentation files in the package root - use comments in code instead

## Project Structure

- Frontend lives under the `react/` folder.
- Page components go in `react/src/pages/<PageName>/`. REPLACE the `<DemoPage>` with something relevant to the User.
- Shared components go in `react/src/components/<ComponentType>/`.
- The main layout is defined in `App.tsx` with routing, and navigation is handled by the `SideNav` component; always update these when adding a new page. Never remove the SideNav
- Navigation configuration is centralized in `react/src/config/navigation.ts`.
- Organize by feature: group related components, pages, and utilities together.
- ALWAYS copy from examples at `resources/examples/pages/` and `resources/examples/components` when possible.

## API Calls and Backend Integration

Use the c3Action helper for all backend calls:

```ts
const data = await c3Action('<TypeName>', '<methodName>', [<args>]);
```

- **IMPORTANT**: `c3Action` returns whatever the backend implementation returns (Python or JavaScript). There is NO wrapper object - don't use `.value`, `.data`, or any other property.

- **ALWAYS reference the examples** in `resources/examples/shared/api.ts` and example pages for correct patterns. Here are the key patterns:

```ts
// fetch() returns { objs: [], count: number }; count is the size of this page, NOT the total.
// Always page (limit + offset); never limit: -1 from the UI. Total comes from fetchCount.
const response = await c3Action('Document', 'fetch', { limit: 50, offset: 0 });
const documents = response.objs; // Access .objs from fetch result
const total: number = await c3Action('Document', 'fetchCount', {});

// Counts / sums per group: one server-side evaluate (GROUP BY), never fetch rows and count in the browser.
// Returns { tuples: [{ cells: [...] }] } in projection order; tuples is absent when nothing matches.
const res = await c3Action('Document', 'evaluate', [{ projection: 'owner.id, count()', group: 'owner.id', limit: 70000 }]);
const countByOwner: Record<string, number> = {};
(res?.tuples ?? []).forEach((t: { cells: { str?: string; number?: number }[] }) => {
  countByOwner[t.cells[0].str ?? ''] = t.cells[1].number ?? 0;
});

// Custom method returns array directly
const cars: Car[] = (await c3Action('Car', 'getAll', [])) || [];

// Custom method returns single object directly
const car: Car = await c3Action('Car', 'getById', [id]);

// Using fetch with filters (see resources/examples/shared/api.ts)
const fetchDocuments = async (limit: number, offset: number, filters?: DocumentFilters) => {
  const filterSpec: Record<string, unknown> = { limit, offset };
  // ... build filter conditions ...
  const response = await c3Action('Document', 'fetch', filterSpec);
  // Grid total must come from fetchCount (same filter, no limit/offset), never response.count
  const totalCount: number = await c3Action('Document', 'fetchCount', { filter: filterSpec.filter });
  return {
    objs: response.objs,
    count: totalCount,
  };
};
```

- **Key distinction**: The built-in `fetch()` method always returns `{ objs: [], count: number }` (`count` is not the grand total; use `fetchCount` for grid `total`). Custom methods like `getAll()` or `getById()` return whatever your Python/JS implementation returns.

- Ensure `<methodName>` exists in `src/<TypeName>.c3typ` and is implemented in `src/<TypeName>.py` or `src/<TypeName>.js`. If missing, create both and sync.
- Handle loading states and error scenarios appropriately.

## Typing and Interfaces

- Always write in **TypeScript** with strict types.
- Add any new entity types to `react/src/Interfaces.tsx`. Use clear, descriptive interfaces:

```ts
export interface WindTurbine {
  id: string;
  identifier: string;
  status: 'Operational' | 'Maintenance' | 'Offline';
  facility: Facility;
  sensors: Sensor[];
  meta: Meta; // Always include meta for C3 entities
}

export interface Sensor {
  id: string;
  temperature: number;
  windTurbine: WindTurbine;
  readings: SensorReading[];
}
```

- Use enums for status fields and other constrained values. Define the allowed values once (a union type or `as const` list in `Interfaces.tsx`) and derive dropdown/filter options from it; never retype the list in components.
- Always include proper typing for API responses and component props.

## Component Architecture & Guidelines

- **Kendo UI + Tailwind CSS** (when react/package.json has `@progress/kendo-*`; for apps built on `src/components/ui/` shadcn primitives, follow the c3-frontend skill instead): Use Kendo UI components with Tailwind CSS for styling:

```tsx
import { Grid, GridColumn } from '@progress/kendo-react-grid';
import { Button } from '@progress/kendo-react-buttons';
import { Input, TextArea } from '@progress/kendo-react-inputs';
import { DropDownList } from '@progress/kendo-react-dropdowns';
import { FontAwesomeIcon } from '@fortawesome/react-fontawesome';
import { faEdit, faTrash, faPlus } from '@fortawesome/free-solid-svg-icons';
```

- **Component structure**: Follow this pattern for all components:

```tsx
import React, { useState, useEffect, useCallback } from 'react';
import { MyEntity } from '@/Interfaces';
import { c3Action } from '@/c3Action';

interface MyComponentProps {
  entityId?: string;
  onUpdate?: (entity: MyEntity) => void;
  isLoading?: boolean;
}

export function MyComponent({ entityId, onUpdate, isLoading = false }: MyComponentProps) {
  const [data, setData] = useState<MyEntity[]>([]);
  const [loading, setLoading] = useState(false);

  const fetchData = useCallback(async () => {
    // API logic here
  }, [entityId]);

  useEffect(() => {
    fetchData();
  }, [fetchData]);

  return <div className="p-4">{/* Component JSX with Tailwind classes */}</div>;
}
```

- **Data grids**: Use Kendo Grid for tabular data with pagination and loading states. Make all grids responsive to page size and full-width using `className="w-full"`.
  Do NOT use `width` in pixels for columns!

```tsx
import { Grid, GridColumn, type GridCustomCellProps, type GridPageChangeEvent } from '@progress/kendo-react-grid';
import { Input, type InputChangeEvent } from '@progress/kendo-react-inputs';

// Row type
interface DocumentRow {
  documentName: string;
  program: string;
  owner: string;
  checklistApplied: boolean;
  attachments: number;
  uploadedBy: string;
  uploadedAt: string;
}

// State for pagination and data
const [documents, setDocuments] = useState<DocumentRow[]>([]);
const [totalCount, setTotalCount] = useState<number>(0);
const [loading, setLoading] = useState<boolean>(true);
const [error, setError] = useState<string | null>(null);
const [pageSize, setPageSize] = useState<number>(10);
const [skip, setSkip] = useState<number>(0);
const [searchText, setSearchText] = useState<string>('');

// Pagination change
const handlePageChange = (event: GridPageChangeEvent) => {
  setSkip(event.page.skip);
  setPageSize(event.page.take);
};

// Custom cell for boolean pill
const ChecklistAppliedCell = (props: GridCustomCellProps<DocumentRow>) => {
  const { checklistApplied } = props.dataItem;
  const cls = checklistApplied ? 'bg-success-weak text-success' : 'bg-gray-weak text-gray';
  return (
    <td {...props.tdProps}>
      <span className={`px-2 py-1 rounded text-xs ${cls}`}>{checklistApplied ? 'Yes' : 'No'}</span>
    </td>
  );
};

// Search input
<div className="flex items-center justify-between mt-4">
  <div className="flex items-center space-x-2">
    <div className="relative">
      <Input
        value={searchText}
        onChange={(e: InputChangeEvent) => setSearchText(e.value)}
        placeholder="Search documents..."
        className="pl-10 w-80"
      />
    </div>
  </div>
</div>;

// Grid with loading, error, and pagination
{
  loading ? (
    <div className="flex items-center justify-center py-8">
      <p className="text-secondary">Loading documents...</p>
    </div>
  ) : error ? (
    <div className="flex items-center justify-center py-8">
      <p className="text-danger">{error}</p>
    </div>
  ) : (
    <Grid
      data={documents}
      skip={skip}
      take={pageSize}
      total={totalCount}
      pageable={{ pageSizes: [10, 25, 50], buttonCount: 5 }}
      onPageChange={handlePageChange}
      className="w-full min-w-[800px]"
      resizable={true}
    >
      <GridColumn field="documentName" title="Document Name" />
      <GridColumn field="program" title="Program" />
      <GridColumn field="owner" title="Owner" />
      <GridColumn
        field="checklistApplied"
        title="Checklist Applied"
        cells={{ data: ChecklistAppliedCell }}
        minResizableWidth={140}
      />
      <GridColumn field="attachments" title="No. Attachments" />
      <GridColumn field="uploadedBy" title="Uploaded by" />
      <GridColumn field="uploadedAt" title="Uploaded at" />
    </Grid>
  );
}
```

- **Styling guidelines**:

  - Use **Tailwind CSS** utility classes for styling
  - Use Kendo UI theme classes for component theming
  - Leverage CSS custom properties for consistent theming
  - Common Tailwind patterns:
    - Layout: `flex`, `grid`, `p-4`, `m-2`, `gap-4`
    - Colors: Use theme-aware classes like `bg-primary`, `text-secondary`, `border-weak`
    - Responsive: `sm:`, `md:`, `lg:` prefixes

- **Forbidden practices**:
  - **NO** `console.log` or `console.error` in production code
  - **NO** inline styles (`style={{ }}`) anywhere - Tailwind CSS classes only
  - Named exports only (no `export default` for components)
  - **NO** any types - always use proper TypeScript interfaces

## Component Guidelines

- **Do not** use `console.log` or `console.error` for debugging.
- Use Kendo UI components with Tailwind CSS styling:
  - Layout: Use Tailwind classes like `flex`, `grid`, `p-4`, `m-2`
  - Data grids: `Grid` from `@progress/kendo-react-grid`
  - Forms: Kendo form components (`Input`, `DropDownList`, `TextArea`) with Tailwind styling
  - Buttons: `Button` from `@progress/kendo-react-buttons`
  - Icons: FontAwesome icons via `@fortawesome/react-fontawesome`
  - Theme-aware classes: `bg-primary`, `text-secondary`, `border-weak`
- Follow React best practices:
  - Use functional components with hooks
  - Implement proper error boundaries
  - Use `useCallback` and `useMemo` for performance optimization
  - Handle loading and error states gracefully
  - ALWAYS Fix all `npm run build` errors and `npm run lint` errors

## State Management

- Use React Context for application-wide state (user info, settings, etc.)
- Use local state (`useState`) for component-specific data
- For complex state logic, use `useReducer`
- Consider React Query for server state management and caching

## Routing and Navigation

- Use React Router for navigation
- Add new routes to `App.tsx` and corresponding navigation items to `SideNav.tsx`
- Implement proper route guards for admin/advanced user features
- Use lazy loading for page components to improve performance

## Performance and Best Practices

- Implement proper loading states for all async operations
- Use React Query or similar for server state management when appropriate
- Optimize expensive computations with `useMemo`
- Avoid unnecessary re-renders with `useCallback`
- Make pages and grids responsive to page/screen size change.
- Use TypeScript strict mode for better type safety
- Only use kendo react components
- Before creating a new component, search `resources/examples/pages/` and `resources/examples/components` for an existing component to copy
- ALWAYS Fix all `npm run build` errors and `npm run lint` errors

## File Operations

- Edit files directly; check backend calls against the real types in src/.

`c3-mcp-cli` is not installed on this VM. Work inside the existing package; if a new one is truly needed, copy the layout of an existing package and say so in the PR.

## Examples and Full Context

- Always provide working, tested code that follows these guidelines.
- ALWAYS read example maps, grids, dashboards, etc. from `resources/examples/pages/` and `resources/examples/components` before making any new components.
- ALWAYS run `npm run build` at the end of changing any UI code.

## 🚨 Final Checklist (MANDATORY)

Before completing ANY frontend task, you MUST:

1. Run `npm run lint` and fix all linting errors
2. Run `npm run build` and fix all errors
3. Confirm all imports are correct (`@/Interfaces`, `@/c3Action`)
4. Sync the package to the SNE yourself (c3-sync skill) and verify it there (c3-verify skill; `c3 exec` fetches for every type the UI shows). Do not hand sync or verification back to the user.

**If any of these checks fail, your work is NOT complete. Fix all errors before proceeding.**

Never create README.md or other documentation files in a C3 package; use code comments.
