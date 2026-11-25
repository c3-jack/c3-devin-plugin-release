---
name: c3-frontend
description: "React frontend for C3 apps: structure, Kendo or shadcn + Tailwind UI, DataTable, c3Action calls, build/lint, and C3 Code UI service setup."
---

# Frontend C3 Instructions

## Reference Dispatch

| Task                                                                                                                                                                                              | Reference File                |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------- |
| **C3 Code only** — adding a frontend to a package, importing/bringing an outside React app into a C3 Code workspace, or diagnosing a broken UI preview (blank screen, 504, "UI service" errors). | `references/code-frontend.md` |
| C3 Design System — styling guidelines, color tokens, border radius, typography, responsive layout principles, and Tailwind/CSS variable reference.                                                | `references/styles.md`        |

> **Note:** `references/code-frontend.md` is **C3 Code specific**. It covers the C3 Code workspace UI service container and `UiServiceMcp` health management. If you are not working on a C3 Code package, ignore this reference.

### ⚠️ When you MUST read `references/code-frontend.md`

- The user is bringing in / importing an outside React app, or scaffolding a frontend on a package that doesn't have one (e.g. `add-react`).
- The UI preview is broken — blank screen, 504, UI service `DEGRADED`/`ERROR`, "Cannot find module …" from Vite, or the same UI error keeps recurring after a fix.
- UI code was copied from another package in the repo.

Keep the package's existing `vite.config.mts` and `src/c3Action.ts`; don't regenerate or hand-patch them.

## ⚠️ CRITICAL: This is a C3 Application, Not a Standalone Web App

**BEFORE writing any frontend code, identify domain entities in the user's spec.** If the spec mentions data objects (shipments, suppliers, contracts, items, users, events, orders, etc.), those MUST be modeled as C3 entity types in `src/` — never as hardcoded TypeScript data files in the frontend.

**The frontend is only ONE PART of a C3 application.** A React app with inline/local data files is NOT a C3 app. You MUST also create C3 entity types, put real data in the SNE (never seed placeholders), and wire the frontend to fetch via `c3Action`.

**"Mock data," "local dataset," or "works offline"** in a user's spec means data loaded into the C3 database — NOT TypeScript constants or JSON files in the ui source folder.

## ⚠️ CRITICAL: Build Validation Required

**MANDATORY AFTER EVERY CHANGE:**

- ✅ **ALWAYS** run `npm run build` after making ANY changes to `.tsx`, `.ts`, or React files (this runs lint, type-check, and bundle in sequence)
- ✅ The build MUST succeed before considering your work complete
- ✅ If build fails, immediately fix ALL errors before proceeding
- ❌ **NEVER** leave uncommitted changes without validating the build passes

### Write lint-clean React the first time

The template build runs ESLint at **error** level as its first step (`npm run build` → `npm run lint && tsc && vite build`), so a single lint error blocks the whole build and the user's preview goes blank. Write code that satisfies these rules up front instead of fixing them reactively:

- **No unused imports or variables** (`@typescript-eslint/no-unused-vars`, still an error). Remove anything you don't use. For an intentionally-unused argument or destructured value, prefix it with `_` (e.g. `(_event) => ...`, `const [, setOpen] = useState(false)`).
- **No `any`** (`@typescript-eslint/no-explicit-any`, still an error). Type API responses and props with real interfaces from `@/Interfaces`. If a shape is genuinely dynamic, use `unknown` and narrow it.
- **Escape JSX entities** (`react/no-unescaped-entities`). Write apostrophes/quotes as `&apos;`/`&quot;`, or wrap the text in braces: `<p>{"It's ready"}</p>`.
- **Prefer real interactive elements** over click handlers on `<div>`/`<span>`. Use `<button type="button">` or `<a>` — this also gives you keyboard accessibility for free.
- **Associate labels with controls**: give the input an `id` and the label a matching `htmlFor` (e.g. `<label htmlFor="name">Name</label><input id="name" />`).

## ⛔ Forbidden Files

**DO NOT CREATE THESE FILES:**

- ❌ README.md files in C3 packages - they are not part of the C3 package structure
- ❌ Documentation files in the package root - use comments in code instead

## ⛔ Forbidden Data Patterns

**DO NOT hardcode domain data in the frontend as your final implementation:**

- ❌ Large TypeScript files with arrays of objects as the data source (e.g., `src/data/myData.ts`)
- ❌ Inline JSON datasets in React components
- ❌ Mock data files in ui source folder that serve as the permanent data layer

**These are acceptable ONLY as temporary placeholders** during Step 3 of the Development Workflow (dummy data). They MUST be replaced with `c3Action` calls by Step 7.

## Project Structure

- Frontend lives under the `react/` folder.
- Page components go in `react/src/pages/<PageName>/`. REPLACE the `<DemoPage>` with something relevant to the User.
- Shared components go in `react/src/components/<ComponentType>/`.
- **Every page MUST be registered as a route.** When you create a page component in `react/src/pages/<PageName>/`, add its `<Route>` to `App.tsx` in the same change — a page with no route renders BLANK when navigated to. For a list/detail feature, register BOTH the list route (`/x`) and the detail route (`/x/:id`). Add a nav item in `SideNav.tsx` / `react/src/config/navigation.ts` only for top-level pages (detail, modal, and sub-pages are routed but typically not in the nav). Never remove the SideNav.
- Navigation configuration is centralized in `react/src/config/navigation.ts`.
- Organize by feature: group related components, pages, and utilities together.
- ALWAYS copy from examples at `resources/examples/pages/` and `resources/examples/components` when possible.

## API Calls and Backend Integration

Use the appropriate helper based on whether the backend method is **static** or **member**:

| Helper           | Use for                                        | Signature                                                                     |
| ---------------- | ---------------------------------------------- | ----------------------------------------------------------------------------- |
| `c3Action`       | Static/class-level methods                     | `c3Action(typeName: string, method: string, spec?: any)`                      |
| `c3MemberAction` | Member methods                                 | `c3MemberAction(typeName: string, method: string, instance: any, spec?: any)` |
| `c3CreateAction` | `create` / `upsert` — **use only when needed** | `c3CreateAction(typeName: string, method: string, spec: any)`                 |

```ts
// STATIC methods, TypeName is always prepended to the POST body
await c3Action('<TypeName>', '<staticMethod>', [<arg1>, <arg2>]);
// → POST body: ["<TypeName>", <arg1>, <arg2>]

// INSTANCE methods, Any identifying object can be the instance (e.g. { id }, { name }, etc.)
// spec can be 'this' (to fetch the full object) or any array of method arguments
await c3MemberAction('<TypeName>', '<memberMethod>', { id: '<instanceId>' }, [<arg1>, <arg2>]);
// → POST body: [{ id: "<instanceId>" }, <arg1>, <arg2>]

// CREATE — c3CreateAction: for create/upsert only; no TypeName or instance prepended
await c3CreateAction('<TypeName>', 'create', { <field1>: <value1>, <field2>: <value2> });
// → POST body: [{ <field1>: <value1>, <field2>: <value2> }]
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

- **Key distinction**: The built-in `fetch()` method always returns `{ objs: [], count: number }` (`count` is not the grand total; use `fetchCount` for the table `totalCount`). Custom methods like `getAll()` or `getById()` return whatever your Python/JS implementation returns.

- Ensure `<methodName>` exists in `src/<TypeName>.c3typ` and is implemented in `src/<TypeName>.py` or `src/<TypeName>.js`. If missing, create both and sync.
- Handle loading states and error scenarios appropriately.

### ⚠️ Fetch with relationships — get the FetchSpec shape right

These two specific failure modes silently break `fetch()` calls and force the UI back to fallback/mock data. Both have been observed in real generated apps — DO NOT repeat them.

**1. Pass the FetchSpec directly. DO NOT wrap it in `{ spec: ... }`.**

`c3Action(typeName, action, spec)` already builds the platform-correct envelope for you. Wrapping the spec in another object produces an invalid request body and the call returns 500.

```ts
// ✅ CORRECT — FetchSpec is the third argument directly
const response = await c3Action('Shipment', 'fetch', {
  limit: 50,
  offset: 0,
  include: 'this, supplier.id, supplier.name, item.id, item.name',
  filter: "status == 'In Transit'",
});

// ❌ WRONG — extra { spec: ... } wrapper, returns 500
const response = await c3Action('Shipment', 'fetch', {
  spec: { limit: 50, offset: 0, include: '...' },
});
```

**2. For nested/related fields, use FLAT dot-notation. DO NOT use parenthetical `field.(sub1,sub2)` syntax.**

The C3 fetch API generates SQL JOINs from the `include` string. Parenthetical syntax produces invalid JOIN clauses and the call returns 500. Flat dot-notation works.

```ts
// ✅ CORRECT — flat dot-notation, comma-separated
include: 'this, agency.id, agency.name, supplier.id, supplier.name'

// ❌ WRONG — parenthetical syntax, returns 500
include: 'this, agency.(id,name), supplier.(id,name)'
```

Always include `this` first when you also need the entity's own scalar fields. If you only need referenced fields, you can omit it.

### ✅ Verifying the wire-up — required before declaring "done"

A `fetch` call that compiles is not the same as a `fetch` call that works. After wiring `c3Action` calls into the UI, **validate the wiring** before declaring the task complete. Use whichever runtime tools your environment provides — in order of preference:

1. **Run the entity's `fetch` directly with `c3 exec`** (e.g. `c3 exec -s $C3_SNE_URL/<app> -t $C3_AUTH_TOKEN 'JSON.stringify(<TypeName>.fetch({ limit: 1, include: "this, refField.id" }))'`) and confirm it returns records — not an error. Do this for every type the UI displays.
2. **Otherwise**, at minimum re-read each `c3Action` / `c3MemberAction` call you wrote and verify against the rules above (no `{ spec: ... }` double-wrap, flat dot-notation in `include`).

Whichever path you take, **delete every mock/dummy data file** (e.g. `ui/react/src/data/mockData.ts`) and remove any inline hardcoded arrays from components once `c3Action` wiring is in place. **There is no fallback after wire-up** — a broken `c3Action` call must surface as a visible error in the UI, never silently hide behind mock data.

If a `fetch` call fails, inspect the error message to find the cause (most commonly the two FetchSpec issues above) and fix it before proceeding.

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

Check react/package.json first. If it has `@progress/kendo-*`, the app is Kendo React + Tailwind: use the c3-frontend rule's Kendo patterns and copy existing components, and skip the shadcn guidance below. The guidance below applies to apps scaffolded with `src/components/ui/`.

- **shadcn-style primitives + Tailwind CSS**: The templates ship a small set of shadcn-style components in `src/components/ui/` built on Radix UI primitives (via the `radix-ui` package) and styled with **Tailwind v4** plus C3 design tokens. Always import primitives from `@/components/ui/*`:

```tsx
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import { Checkbox } from '@/components/ui/checkbox';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter } from '@/components/ui/dialog';
import { Tabs, TabsList, TabsTrigger, TabsContent } from '@/components/ui/tabs';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { DataTable, type ColumnDef } from '@/components/ui/data-table';
import { Skeleton } from '@/components/ui/skeleton';
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from '@/components/ui/collapsible';
import { cn } from '@/lib/utils';
// Icons — use lucide-react
import { Pencil, Trash2, Plus, Search, Smile } from 'lucide-react';
// Use: <Pencil className="size-4" /> or <Smile className="size-4" aria-hidden />
```

- **What's available** (in `src/components/ui/`): `button`, `input`, `textarea`, `checkbox`, `select`, `dialog`, `tabs`, `table`, `data-table`, `skeleton`, `collapsible`. If you need another shadcn primitive, generate it with the shadcn CLI or copy the official source — keep it in `src/components/ui/` and follow the same patterns.

- **Charts**: use **Recharts** (`recharts`) for charts (line, bar, pie, area). The templates wrap charts in `<ResponsiveContainer>`.

- **Icon Usage Guidelines**:

  - Use `lucide-react` icons — the standard icon library for C3 Code projects
  - Size with Tailwind: `className="size-4"` (small, 1rem), `className="size-5"` (medium, 1.25rem)

- **Component structure**: Follow this pattern for all components:

```tsx
import React, { useState, useEffect, useCallback } from 'react';
import { MyEntity } from '@/Interfaces';
import { c3Action } from '@/c3Action';
import { Button } from '@/components/ui/button';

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

- **Data grids**: Use the shared **`DataTable`** at `@/components/ui/data-table` (TanStack Table + shadcn Table) for tabular data — it handles sorting, pagination (client or server), and empty states. Define columns with `ColumnDef<TData>`. Make grids full-width via Tailwind (e.g. `className="w-full"`) — do **not** use pixel widths.

```tsx
import { DataTable, type ColumnDef } from '@/components/ui/data-table';

interface DocumentRow {
  documentName: string;
  owner: string;
  checklistApplied: boolean;
}

const columns: ColumnDef<DocumentRow>[] = [
  { accessorKey: 'documentName', header: 'Document Name' },
  { accessorKey: 'owner', header: 'Owner' },
  {
    accessorKey: 'checklistApplied',
    header: 'Checklist Applied',
    // Custom cell renderer — return any JSX
    cell: ({ row }) => (
      <span className={row.original.checklistApplied ? 'text-success' : 'text-danger'}>
        {row.original.checklistApplied ? 'Yes' : 'No'}
      </span>
    ),
  },
];

// Server-side pagination (omit `pagination` for client-side)
<DataTable
  data={documents}
  columns={columns}
  pagination={{
    pageIndex,
    pageSize,
    totalCount,
    mode: 'server',
    pageSizes: [10, 25, 50],
    onPageChange: (nextIndex, nextSize) => {
      setPageIndex(nextIndex);
      setPageSize(nextSize);
    },
  }}
/>;
```

- **Forbidden practices**:
  - **NO** `console.log` or `console.error` in production code
  - **NO** inline styles — use Tailwind CSS classes
  - **NO** `any` types — always use proper TypeScript interfaces
  - Named exports only (no `export default` for components)

## Component Guidelines

- **Do not** use `console.log` or `console.error` for debugging.
- Use shadcn-style primitives with Tailwind CSS styling:
  - Layout: Use Tailwind classes like `flex`, `grid`, `p-4`, `m-2`
  - Data grids: `DataTable` from `@/components/ui/data-table` (or raw `Table` from `@/components/ui/table` for static layouts)
  - Forms: `Input`, `Textarea`, `Checkbox`, `Select` from `@/components/ui/*`
  - Buttons: `Button` from `@/components/ui/button`
  - Dialogs / modals: `Dialog` family from `@/components/ui/dialog`
  - Tabs: `Tabs` family from `@/components/ui/tabs`
  - Charts: `recharts` (line, bar, pie, area) wrapped in `<ResponsiveContainer>`
  - Icons: `lucide-react` — the standard icon library for C3 Code projects
  - Theme-aware classes: `bg-primary`, `text-secondary`, `border-weak`, `c3-card`
- Follow React best practices:
  - Use functional components with hooks
  - Implement proper error boundaries
  - Use `useCallback` and `useMemo` for performance optimization
  - Handle loading and error states gracefully
  - ALWAYS Fix all `npm run build` errors

## Routing and Navigation

- Use React Router for navigation
- Add new routes to `App.tsx` and corresponding navigation items to `SideNav.tsx`
- Implement proper route guards for admin/advanced user features
- Use lazy loading for page components to improve performance

## Error Handling

- Use try/catch blocks to wrap API calls to the backend
- Use try/catch blocks in event handler functions, if the event handler functions include business logic beyond just setting state values
- Import and use the `useErrorBoundary` hook defined in `ErrorBoundary.tsx`
- In catch blocks, use the function `reportError`, which is returned by the `useErrorBoundary` hook, so that our custom error handling functionality is activated
- DO NOT EVER create a try/catch block with an empty catch block; ALWAYS use `reportError` function, then add any additional logic needed in the catch block
- Examples of correct and incorrect error handling below:

```tsx
// Importing and using useErrorBoundary hook
import { useErrorBoundary } from '@/components/ErrorBoundary/ErrorBoundary';
const { reportError } = useErrorBoundary();

// GOOD: Using `reportError` function in try/catch block in API call
const handleDeleteUser = async (userId: string) => {
  try {
    await c3Action('User', 'remove', { id: userId });
    fetchData();
  } catch (err) {
    reportError(err);
  }
};

// GOOD: Using `reportError` function in event handler
const handleButtonClick = (e: Event) => {
  try {
    if (e.value === 'foo') {
      setSomeStateValue('bar');
    } else {
      setSomeStateValue('baz');
    }
  } catch (err) {
    reportError(err);
  }
};

// BAD: Empty catch block - do not do this
const handleAddUser = async (userInfo: object) => {
  try {
    await c3Action('User', 'add', userInfo);
  } catch {}
};
```

## Performance and Best Practices

- Implement proper loading states for all async operations
- Use React Query or similar for server state management when appropriate
- Optimize expensive computations with `useMemo`
- Avoid unnecessary re-renders with `useCallback`
- Make pages and grids responsive to page/screen size change.
- Use TypeScript strict mode for better type safety
- Use the shadcn-style primitives in `src/components/ui/*`.
- Before creating a new component, search `resources/examples/pages/` and `resources/examples/components` for an existing component to copy
- ALWAYS Fix all `npm run build` errors
- For responsive breakpoints, use the shared hooks in `src/hooks/`:
  - `useMdBreakpointUp()` — true when viewport is at least `md` (≥ 768px)
  - Do NOT use raw `window.innerWidth` checks; prefer these reactive hooks instead.

## File Operations

- Edit files directly; check backend calls against the real types in src/.

### Package Creation

`c3-mcp-cli` is not installed on this VM. Work inside the existing package; to create one, copy the layout of an existing package and say so in the PR.

## 🚨 Final Checklist (MANDATORY)

Before completing ANY frontend task, you MUST:

1. ✅ Run `npm run build` - This runs lint, type-check, and bundle; fix all errors
2. ✅ Verify no TypeScript compilation errors
3. ✅ Confirm all imports are correct and components render properly
4. ✅ **Verify C3 entity types exist** in `<pkg_name>/src/` for ALL domain entities displayed in the UI
5. ✅ **Verify the entity types have real data in the SNE** (no seed placeholders)
6. ✅ **Verify the UI fetches from the C3 backend** using `c3Action` — no hardcoded data files as the final data source
7. ✅ **Verify the wiring works at runtime** using whatever tools the environment provides — run a `<TypeName>.fetch()` via `c3 exec` (preferred), or use browser automation if available, or at minimum re-read the `c3Action` calls against the FetchSpec rules above
8. ✅ **No mock/dummy/fallback data files remain in `ui/react/src/`** — after wire-up, the UI either renders real backend data or shows an error; it does NOT fall back to hardcoded data

9. ✅ **Sync and verify it yourself** (c3-sync, then c3-verify skills). Never end by asking the user to sync or check the app.

**If any of these checks fail, your work is NOT complete. Fix all errors before proceeding.**
