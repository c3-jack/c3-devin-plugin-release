# Python runtimes, package layout, SNE bootstrap, seed data

## C3 Python Runtime System
- Two layers: a human-edited spec metadata/ImplLanguage.Runtime/<name>.json (languageVersion, repositories, libraries) and 4 generated lockfiles metadata/Py.Runtime/py.<ver>-<name>-{client-ipython,client-ipython-test,server-py4j,server-py4j-test}.json. Edit the spec, re-resolve, commit all 5 files in one PR. Never hand-edit lockfiles (runtimeSize and lastResolvedTime are generated).
  {"type":"ImplLanguage.Runtime","name":"py-reports","languageVersion":"3.12","repositories":["anaconda","conda-forge","defaults"],"libraries":["pip pdfplumber","conda python<3.12.12"]}
- Put the spec in the package that uses it. Do not create dedicated runtime packages or deserSource pointers. A runtime cannot be overridden from a parent package; change it where it is defined.
- Resolve with Py.resolveRuntime() (not upsertRuntime), run from Jupyter on an SNE that has the package synced and the app running:
  1. Edit the spec. 2. Open Jupyter on the SNE (JupyterHub.ensureService() in the static console if it will not start) and select the runtime kernel. 3. Optionally dry-run the conda part: mamba create --name dry-run --dry-run "<pkg>" -c defaults -c anaconda -c conda-forge. 4. Call Py.resolveRuntime with the spec JSON; all 4 Py.Runtime results must come back. Errors: resolved['seededRuntimes']['py-<name>-server-py4j-test']. 5. If lastResolvedTime did not update, upsert each seeded runtime. 6. Re-sync if the 5 files are not in the workspace, commit all 5.
- Pins: conda `"conda python<3.12.12"` (use when a patch version is missing from the channel and provisioning fails), pip `"pip pkg==X.Y.Z"`. Pins include the conda build hash in the lockfile; a channel without that exact artifact fails to provision. When upgrading a library, you may need to pin a formerly transitive dependency too (geopandas needed pandas pinned). With several upgrades at once use >= to avoid conflicts.
- Switching a method to another existing runtime is only the suffix in the .c3typ (`runModel: function(...): string py-reports`); the suffix must exactly match the runtime `name`. Delete a runtime by deleting the spec and its 4 lockfiles.
- Pip-only packages appear in lockfiles as {"name":"pkg==1.2.3","packageManager":"pip"}; that is normal. Re-resolving often bumps openssl, sqlite, tzdata and similar; also normal.
- A parent runtime must be upgraded and its 5 files copied in before resolving the child.
- Hangs: if resolve runs 45+ minutes with no output, the dependency tree is incompatible and the error never surfaces. Build the conda env by hand in the Jupyter terminal (mamba create), then pip install the pip packages; yellow pip logs name the culprit. `conda-tree depends --full -t <pkg>` and `conda-tree whoneeds <pkg>` inspect the tree.
- A killed kernel can leave a Py.resolveRuntime action running; a second resolve then never completes or errors. Kill orphaned actions first.
- Licensed packages (e.g. a solver): isolate in a named runtime, tag only the functions that need it, and pass license credentials as function arguments, not in the runtime.

## C3 Runtime Named Isolation
- Tag a function with a named runtime to run only it there: BROKEN `runModel: function(id: string): string py` (default runtime, package missing). FIXED `runModel: function(id: string): string py-reports` where `py-reports` equals the `name` in metadata/ImplLanguage.Runtime/py-reports.json. See Python Runtime System for creating and resolving the runtime.

## C3 Package Structure
- Layout (one type per .c3typ; the .js/.py impl has the same base name):
  Library.c3pkg.json
  src/entity/Book/Book.c3typ, Book.js, Book.py (py optional)
  src/enum/StatusEnum.c3typ
  src/helper/LibraryHelper.c3typ, LibraryHelper.js
  seed/Library.Book/Library.Book.json
  test/js-rhino/test_Book.js, test/py/test_Book.py
  react/ (package.json, src/components, src/pages, src/utils/c3.ts)
- c3pkg.json: `{ "name": "Library", "version": "1.0.0", "dependencies": { "testtools": "8.11" } }`. Pin dependencies to the server MAJOR.MINOR (e.g. "8.11"); `"*"` fails to resolve. Add only packages the app uses; check .vs-cache/ for what is available.
- Package names are camelCase. To create one, copy the layout of an existing package.

## C3 SNE Bootstrap For c3 CLI Sync
- Order matters on a brand-new env: create the dev (ide) app and sync into it BEFORE creating the target app. Creating the target app before its package was ever synced leaves a permanently broken app ('private key for app <id> is empty'; it cannot be terminated either). The only fix is terminating the whole env and starting over.
- Sequence: (1) `c3 env create <name> -s <studioUrl> -W`, poll `c3 env status` until RUNNING (the create exit code can report PENDING_START or STARTING); (2) `c3 app create -w <workspace> -s <studioUrl> --env <name> -p ide -n dev -W`; (3) `c3 sync -s https://<cluster>/<env>/dev -e`; (4) `c3 app create ... -p <rootPkg> -n <appName> -W`.
- `-s` for `c3 env create|list|status|terminate` and `c3 app create --env` is the STUDIO app's URL, not the target env URL (that 404s with 'Env.forName failed'). `c3 sync` and per-app `c3 app status|start|terminate` take the env's own app URL.
- `c3 env terminate` returns immediately but the name is not freed right away; a quick re-create with the same name can 500 'an env with the name <name> already exists'. Use a different name.

## C3 Seed Data
- Seed only when the task needs real fixtures; do not add seed data as a placeholder to look at. Put the data in the environment instead.
- Add seed data only when asked. Path seed/<Pkg.Type>/<Pkg.Type>.json using the full namespaced type name (e.g. seed/Library.Book/Library.Book.json); in a package this change creates, use data/<Pkg.Type>/<Pkg.Type>.json instead (seed/ fails its first syncs); an array of objects, each with an id (descriptive, e.g. seed_book_dune) and all required fields; references as { "id": "refId" }; never meta.
  [{ "id": "seed_book_dune", "title": "Dune", "isbn": "1234567890", "status": "Available", "shelf": { "id": "seed_shelf_a" } }]
