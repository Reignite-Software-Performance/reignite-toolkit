#!/usr/bin/env bash
# Installs the freshly packed Reignite.BuildStamp from $1 (a folder of .nupkg files) into a throwaway web project, the way
# a customer would, publishes it, and checks reignite-build.json: present in build and publish output, commit is the
# test repo's HEAD, and the credential in the remote URL was stripped.
set -euo pipefail
# Git Bash on Windows: pwd -W gives D:/... (NuGet reads a /d/... path as C:\d\...).
feed="$(cd "$1" && (pwd -W 2>/dev/null || pwd))"
version="$2"
work="$(mktemp -d)"
cd "$work"
git init -q
git remote add origin https://user:topsecret@example.test/acme/shop.git
cat > nuget.config <<XML
<configuration><packageSources><clear/><add key="local" value="$feed"/><add key="nuget" value="https://api.nuget.org/v3/index.json"/></packageSources></configuration>
XML
cat > shop.csproj <<XML
<Project Sdk="Microsoft.NET.Sdk.Web">
  <PropertyGroup><TargetFramework>net10.0</TargetFramework></PropertyGroup>
  <ItemGroup><PackageReference Include="Reignite.BuildStamp" Version="$version" PrivateAssets="all" /></ItemGroup>
</Project>
XML
echo 'using Microsoft.AspNetCore.Builder; var app = WebApplication.Create(); app.Run();' > Program.cs
git add -A && git -c user.email=ci@example.test -c user.name=ci commit -qm init
head="$(git rev-parse HEAD)"
# Isolated package cache so a previously installed copy of the same version can never stand in for this build.
export NUGET_PACKAGES="$work/.packages"
# Exercise the git path (the one that strips remote-URL credentials). On a CI runner the CI's own variables would
# otherwise win and stamp the toolkit's commit instead of this test repo's.
for v in GITHUB_ACTIONS GITHUB_HEAD_REF GITHUB_REF_NAME GITHUB_REPOSITORY GITHUB_RUN_ID GITHUB_SERVER_URL GITHUB_SHA \
  BUILD_BUILDID BUILD_REPOSITORY_URI BUILD_SOURCEVERSION SYSTEM_COLLECTIONURI SYSTEM_TEAMPROJECT \
  GITLAB_CI CI_COMMIT_REF_NAME CI_COMMIT_SHA CI_PIPELINE_ID CI_PIPELINE_URL CI_PROJECT_URL \
  BITBUCKET_BRANCH BITBUCKET_BUILD_NUMBER BITBUCKET_COMMIT BITBUCKET_GIT_HTTP_ORIGIN \
  JENKINS_URL GIT_COMMIT GIT_URL BUILD_NUMBER BUILD_URL TEAMCITY_VERSION BUILD_VCS_NUMBER; do unset "$v"; done
dotnet publish -c Release -o out --nologo -v q
for f in out/reignite-build.json "$(find bin -name reignite-build.json | head -1)"; do
  [ -f "$f" ] || { echo "::error::missing $f"; exit 1; }
  grep -q "\"commit\": \"$head\"" "$f" || { echo "::error::$f does not carry HEAD $head"; cat "$f"; exit 1; }
  if grep -q topsecret "$f"; then echo "::error::$f leaked the remote URL credential"; exit 1; fi
  echo "ok: $f"
done
