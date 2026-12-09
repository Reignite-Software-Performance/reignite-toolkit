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
dotnet publish -c Release -o out --nologo -v q
for f in out/reignite-build.json "$(find bin -name reignite-build.json | head -1)"; do
  [ -f "$f" ] || { echo "::error::missing $f"; exit 1; }
  grep -q "\"commit\": \"$head\"" "$f" || { echo "::error::$f does not carry HEAD $head"; cat "$f"; exit 1; }
  if grep -q topsecret "$f"; then echo "::error::$f leaked the remote URL credential"; exit 1; fi
  echo "ok: $f"
done
