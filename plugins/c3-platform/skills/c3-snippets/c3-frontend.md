# React frontend, c3Action, inbound REST

## C3 React Frontend Patterns
- Kendo React components and Tailwind; copy from react/resources/examples/ before writing new components. TypeScript strict. Keep a modal in its page file unless several pages reuse it. Fix all `npm run build` and `npm run lint` errors before finishing.
- Never build filter strings from user input in the frontend; pass structured params to a backend method that builds the filter with the Filter API (see userFetch Pattern). Do not use limit -1 from the UI; paginate (skip/take mapped to offset/limit) and show totals from fetchCount.
- Data fetch with loading and error handling (c3Action returns the backend value directly, so use `res?.objs`):
  const [data, setData] = useState<Book[]>([]);
  const [loading, setLoading] = useState(true);
  useEffect(() => {
    const load = async () => {
      setLoading(true);
      try {
        const res = await c3Action('Book', 'userFetch', [{ include: 'this, shelf.this', limit: 50 }]);
        setData(res?.objs || []);
      } catch { setData([]); } finally { setLoading(false); }
    };
    load();
  }, [shelfId]);
- Kendo Grid: custom cells via `cells={{ data: CustomCell }}` (not `cell=`), `style={{ width: '100%' }}`, no pixel widths on GridColumn, handle loading/error/empty before rendering, skip/take state updated in onPageChange.
- Styling: Tailwind classes. Inline styles only for a genuinely dynamic value (a computed color or width); a static link color is a Tailwind class.
- Reset a child's selection when a parent filter changes, but not when the parent applies saved state: parent bumps a version counter prop in the change callback and sets a ref before applying saved state so that one change is skipped; child does useEffect(() => setSelected(null), [filterChangeVersion]).
- ComboBox with server-side search: debounce the text (300ms), refetch in useEffect; the backend builds Filter.containsIgnoreCase('name', text).
- Multiselect fields: convert between array (UI) and delimiter-separated string (backend). Initialize form state in useEffect when the modal opens; validate before save, collect `{ field, message }[]`.
- CSV export: build header + rows, join, `new Blob([csv], { type: 'text/csv' })`, `URL.createObjectURL`, click a temporary anchor, revokeObjectURL. Quote and escape cell values.
- When the backend adds a response field: add it to the Raw interface, map it in the transform to the display interface, then use it in the UI. Entity interfaces live in react/src/Interfaces.tsx; do not duplicate enum values in TSX, import or derive them.

## C3 React Integration Architecture
- The React app lives in the package's react/ folder and talks to the backend over HTTP: every function declared in a .c3typ is an endpoint at ./api/8/TypeName/methodName, called through the c3Action helpers in react/src/utils/c3.ts.
- c3Action(typeName, actionName, spec): static methods. c3CreateAction(typeName, 'create' | 'merge', obj): creates/upserts (payload is JSON.stringify([spec])). c3MemberAction(instance, methodName, args): instance methods. c3Action returns the backend return value directly; for fetch that is `{ objs, count }`, so read `res?.objs`, never `res?.data?.objs`.
- Argument shapes: fetch takes the spec object directly; custom methods take an array of positional args.
  const a = await c3Action('Book', 'fetch', { include: 'this', limit: 50 });
  const b = await c3Action('Book', 'userFetch', [{ include: 'this', limit: 50 }]);
  const c = await c3Action('LibraryHelper', 'calculate', [param1, param2]);
- useUserContext() (contexts/AppStateProvider.tsx) returns { userGroupId, userGroupType, userGroupName }; use it to pass the user's scope to the backend, which enforces it (see userFetch Pattern). Do not trust a frontend-built filter for access control.

## C3 React Package Setup
- New package or frontend: copy the layout of an existing package; `c3-mcp-cli` is not available. Verify by checking that src/ exists in the new package.
- Then add the c3pkg.json dependencies the package actually uses (check .vs-cache/ for what exists on the cluster).

## C3 c3Action Frontend
- c3Action(typeName, actionName, spec?): Promise of the backend's return value, POSTed to ./api/8/{TypeName}/{actionName}. See React Integration Architecture for argument shapes and c3CreateAction/c3MemberAction.
- Fetch: `const res = await c3Action('Book', 'fetch', { include: 'this', limit: 50 }); const items = res?.objs || [];`. Custom method with one spec: `c3Action('Book', 'userFetch', [{ include: 'this', limit: 50 }])`. Multiple params: `c3Action('Book', 'method', [specObj, param2])`.
- Merge/upsert from the UI: c3CreateAction('Book', 'merge', obj). Wrap calls in try/catch with loading state.
- Never put user input into a filter string on the client; send values as params and let the backend build the filter.

## C3 RESTful Inbound Endpoints
- Every type method is exposed at POST <base>/api/8/TypeName/methodName with a JSON body; static methods take `["TypeName", argObj]` (e.g. fetch: `["Book",{"limit":1,"include":"this"}]`). `mixes REST` is for OUTBOUND calls; @restful / Restful is for inbound.
  @restful(endpoint='library')
  type LibraryApi mixes Restful {
    @restful(subPath='books/:genre')
    byGenre: function(genre: !string)
  }
  Rules: order subPaths most specific first; endpoint paths are globally unique; @restful(postBody=true) for a JSON body on exactly one param; a Restful method taking `req: HttpRequest` gets raw request access.
- mergeBatch over REST: the objs list is the first positional arg: `["Book", [obj1, obj2]]`. BROKEN `["Book",{"objs":[...]}]` returns HTTP 500 'Invalid value {objs:[...]} for parameter: objs'. Strip meta, version and typeIdent from fetched objs before merging.
- Auth on OIDC-fronted clusters: the header the C3 vite dev proxy sets is `Authorization: c3auth=<token>`; `Bearer <token>` returns 401 with `authorization: invalid` and a login redirect. HttpRequest Outbound documents the Cookie form `c3auth=<token>`. Only the proxy form is evidenced for this file's REST calls; try the other if one 401s.
- Tokens are short-lived JWTs with exp in MILLISECONDS. An expired token looks identical to a wrong header (`authorization: invalid`); decode exp first. A JSON 404/500 body means you are authenticated and inside the app.
