# Reignite toolkit

Tools for Reignite Software Performance customers to add to their own builds and pipelines. Each folder is
self-contained: copy what you need into your repository.

| Folder | What it does |
|---|---|
| [`build-stamp/`](build-stamp/README.md) | Writes `reignite-build.json` (repository, branch, commit, build) into your build output, so Reignite's production profilers can tie a trace to the exact code that was running. Install the `Reignite.BuildStamp` NuGet package, import the MSBuild targets file, or run the PowerShell script as a pipeline step. |

Documentation: https://docs.reigniteperformance.com/profiling-in-production/build-stamp.html

## Releasing Reignite.BuildStamp (maintainers)

Bump `<Version>` in `build-stamp/Reignite.BuildStamp.csproj`, merge, then push the tag `build-stamp-v<version>`. The
`publish-build-stamp.yml` workflow packs, installs the package into a test web project, checks the stamp, and pushes to
nuget.org with trusted publishing (no stored API key).

## License

Reignite Source-Available License 1.0 (see [LICENSE](LICENSE) and [NOTICE](NOTICE)). Development, testing, staging and
evaluation are free. Production use requires an active Reignite plan: https://reigniteperformance.com
