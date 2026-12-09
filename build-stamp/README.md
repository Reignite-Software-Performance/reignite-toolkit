# Reignite build stamp: telling Reignite which code is running

When a Reignite profiler captures a slow request in production, the fix has to start from **the exact code that was running**, not from today's `main`. Your team is usually already ahead of production, often in the middle of large changes, and a fix cut from the wrong commit will not apply cleanly.

The profilers can't work out the commit from a running process. Your build knows it, so your build writes it down.

**What you do:** add one build-time package (or one pipeline step). It writes a small file, `reignite-build.json`, next to your app's assemblies. It ships with every deployment and the Reignite profilers read it.

## What the file contains

```json
{
  "schemaVersion": 1,
  "repository": "https://github.com/acme/shop",
  "branch": "release/2.4",
  "commit": "0123456789abcdef0123456789abcdef01234567",
  "buildId": "777",
  "buildUrl": "https://github.com/acme/shop/actions/runs/777",
  "project": "Shop.Web",
  "configuration": "Release",
  "builtUtc": "2026-12-08T16:58:10Z",
  "stampedBy": "github-actions",
  "stampVersion": "1.0.0"
}
```

**What it does not contain:** source code, secrets, machine names, or user names. Credentials embedded in a git remote URL (`https://user:token@…`) are removed before writing. The file is 400 bytes and is never loaded by your application.

**Where it lands:**
- **.NET Framework web apps:** `bin\reignite-build.json`. IIS never serves `bin\`, so the file is not publicly readable.
- **.NET (ASP.NET Core):** the app folder, next to `YourApp.dll`. Only `wwwroot\` is served, so this folder is not reachable either.

## Option A: the NuGet package (recommended)

Add [`Reignite.BuildStamp`](https://www.nuget.org/packages/Reignite.BuildStamp) to the **web project** (the one you publish):

```powershell
dotnet add package Reignite.BuildStamp
```

```xml
<PackageReference Include="Reignite.BuildStamp" Version="1.0.0" PrivateAssets="all" />
```

Classic `packages.config` web projects: `Install-Package Reignite.BuildStamp` (it adds the import to your `.csproj`).

Every `build` and `publish` then writes the file: `dotnet publish`, Visual Studio publish, MSBuild Web Deploy and Kudu/App Service builds. The package is build-time only: no assembly, nothing at runtime, and not passed on to your own consumers.

## Option B: import the targets file (no package)

Copy [`build/Reignite.BuildStamp.targets`](build/Reignite.BuildStamp.targets) into your repository (for example `build/`), then import it at the end of the web project:

```xml
<Import Project="..\build\Reignite.BuildStamp.targets" />
```

It behaves exactly like the package.

Options A and B fill each field from the first of these that has it:

1. MSBuild properties you set yourself: `ReigniteRepository`, `ReigniteBranch`, `ReigniteCommit`, `ReigniteBuildId`, `ReigniteBuildUrl`.
2. Your CI system's built-in variables: GitHub Actions, Azure DevOps, GitLab, Bitbucket Pipelines, Jenkins (Git plugin), TeamCity.
3. `git` in the project folder.

Settings:

| Property | Default | Effect |
|---|---|---|
| `ReigniteBuildStampEnabled` | `true` | `false` turns the stamp off |
| `ReigniteBuildStampRequired` | `false` | `true` fails the build (error `RBS001`) when no commit can be found. Recommended for release pipelines |

If no commit is found, the build still succeeds and shows warning `RBS001`.

## Option C: a pipeline step (no project change)

Download [`tools/reignite-stamp.ps1`](tools/reignite-stamp.ps1) and run it as a step **after publish**, from inside your repository's checkout. It applies the same rules and writes the same file. It needs Windows PowerShell 5.1 or PowerShell 7, and `git` when no CI variables are present.

```powershell
# .NET Framework web app
./reignite-stamp.ps1 -Output ./publish/bin -Required
# .NET
./reignite-stamp.ps1 -Output ./publish -Required
```

GitHub Actions example:

```yaml
- name: Reignite build stamp
  shell: pwsh
  run: ./build/reignite-stamp.ps1 -Output ./publish -Required
```

Azure DevOps example:

```yaml
- task: PowerShell@2
  displayName: Reignite build stamp
  inputs:
    filePath: build/reignite-stamp.ps1
    arguments: -Output $(Build.ArtifactStagingDirectory)/publish -Required
```

## Option D: App Service settings (last resort)

If the build can't be touched at all, set these app settings at deployment time:
- `REIGNITE_CODE_COMMIT`: the full commit sha, never a branch name
- `REIGNITE_CODE_REPOSITORY`: `owner/repo` or the repository URL
- `REIGNITE_CODE_BRANCH`

This is weaker than A, B or C: the setting describes what the deployment *says* it deployed, and it goes stale if someone deploys without updating it.

## How the profilers decide (strongest first)

| Source | Recorded as | When it applies |
|---|---|---|
| `reignite-build.json` | `build-stamp` | Options A, B or C |
| App Service `SCM_COMMIT_ID` | `scm-commit-id` | App Service deployments from source control (Kudu) |
| `AssemblyInformationalVersion` `x.y.z+<sha>` | `assembly-version` | .NET SDK builds from a git checkout (on by default since .NET 8) |
| `REIGNITE_CODE_COMMIT` | `deployment-pin` | Option C |

Every trace records which source it used. If none applies, Reignite records that it doesn't know, rather than guessing. An engineer then has to establish the code version by hand before any fix is proposed.

## Check that it works

1. Publish as you normally do, then look for `reignite-build.json`: in `bin\` for .NET Framework, or next to your app's DLL for .NET.
2. Confirm `commit` is a 40-character sha and `stampedBy` names your CI system (or `git`).
3. After deployment, App Service Kudu (`https://<site>.scm.azurewebsites.net/DebugConsole`) shows the file under `site\wwwroot\bin` (.NET Framework) or `site\wwwroot` (.NET).

## Access Reignite needs to the repository

To propose a fix, Reignite needs **read access to the repository** named in the stamp, and permission to open a **draft pull request** from a branch it creates.

The fix is deliberately small: one concern, a few lines, no refactoring, formatting or dependency changes. It is cut from the stamped commit and reviewed by a Reignite performance architect before your team sees it as ready for review. Merging and deploying stay entirely with your team.

## License

Reignite Source-Available License 1.0 (see LICENSE and NOTICE). Development, testing, staging and evaluation are free.
Production use requires an active Reignite plan: https://reigniteperformance.com
