# Reignite toolkit

Tools for Reignite Software Performance customers to add to their own builds and pipelines. Each folder is
self-contained: copy what you need into your repository.

| Folder | What it does |
|---|---|
| [`build-stamp/`](build-stamp/README.md) | Writes `reignite-build.json` (repository, branch, commit, build) into your build output, so Reignite's production profilers can tie a trace to the exact code that was running. An MSBuild targets file to import, or a PowerShell script for a pipeline step. |

Documentation: https://docs.reigniteperformance.com/profiling-in-production/build-stamp.html
