---
description: Verify platform APIs exist before using them
trigger: glob
globs: "{src/**,.vs-cache/platform/src/**}"
---
Before using any platform API (a type, method, or field), grep .vs-cache/platform/src/ and src/ to confirm it exists and copy its exact signature. If it isn't found there, don't use it.
