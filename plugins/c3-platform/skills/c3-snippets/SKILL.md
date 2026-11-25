---
name: c3-snippets
description: "Lookup of known C3 gotchas and snippets: types, fetch/filter, CRUD, JS/Python impls, jobs, runtimes, React c3Action, testing."
---
Topic files hold copy-pasteable C3 patterns and gotchas, often BROKEN then FIXED. Read only the file for your task, then follow the FIXED version. The platform source in .vs-cache/ outranks these files.

- c3-crud.md: create/merge/mergeBatch/mergeAll, removing, clearing fields to null, parent+children create. Sections: Batch Operations; Bulk Update mergeAll; CRUD Operations; CRUD Semantics; Clearing Stored Fields to Null; Delete Patterns; Transactional Create Pattern; withField Pattern.
- c3-fetch.md: fetch/fetchCount/include/paging, fetchObjStream, large-data and performance rules. Sections: Fetch Patterns; Fetch Count Is Page Size Not Table Total; Streaming fetchObjStream; Performance Best Practices.
- c3-filter-evaluate.md: Filter builder, evaluate/GROUP BY, order/sort, expression functions, DateTime. Sections: Filter API; Evaluate API; Order and Sort Expressions; Expression Engine Functions; DateTime Operations.
- c3-types.md: writing a .c3typ: entity/enum/field syntax, calc fields, spec types, annotations, param defaults. Sections: Entity Type Syntax; Enum Type Syntax; Field Types Complete; Calc Fields; Spec Types; Reserved Keywords; Type Annotations; Private Methods.
- c3-type-system.md: type kinds, mixins, extends/polymorphism, remix, Config, changelog. Sections: Type System; Mixin Pattern; Mixin Types Complete; Extendable Type Polymorphism; Remix Pattern; Config Pattern; Changelog Pattern.
- c3-backend.md: writing JS/Python impls, execution tags, lifecycle hooks, logging, utilities. Sections: JS Implementation Patterns; JS Implementation Rules; Execution Tags; Lifecycle Hooks; Python Implementation Rules; py-agents Tag; Utility Functions.
- c3-integration.md: outbound HTTP, file ingestion, transforms, general gotchas. Sections: HttpRequest Outbound REST Pattern; Common Gotchas; Platform Gotchas; Data Transforms; SourceFile Ingestion.
- c3-jobs.md: BatchJob, MapReduce, AsyncAction, CronJob, Workflow, timeseries, schema migration. Sections: BatchJob Pattern; MapReduce Pattern; AsyncAction Pattern; CronJob Pattern; Workflow API; Timeseries Pattern; Schema Migration.
- c3-runtime-env.md: Python runtimes and lockfiles, package layout, SNE/CLI bootstrap, seed data. Sections: Python Runtime System; Runtime Named Isolation; Package Structure; SNE Bootstrap For c3 CLI Sync; Seed Data.
- c3-frontend.md: React pages, c3Action/c3CreateAction, inbound REST endpoints. Sections: React Frontend Patterns; React Integration Architecture; React Package Setup; c3Action Frontend; RESTful Inbound Endpoints.
- c3-access-testing.md: userFetch org scoping, ACL, roles, TestApi tests. Sections: userFetch Pattern; ACL Pattern; Role Naming Convention; Testing Patterns.
