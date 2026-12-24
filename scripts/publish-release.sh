#!/bin/bash
# Publishes a draft release that CI could not sign: checks its packages and signs its ZIP with the backup key from the
# keychain.
#
#   scripts/publish-release.sh vX.Y.Z [key-name]
#
# Needs the GitHub CLI, signed in to an account that can publish releases.
set -euo pipefail

fail() {
  echo "error: $*" >&2
  exit 1
}

tag="${1:-}"
key_name="${2:-primary}"
[[ "${tag}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Usage: scripts/publish-release.sh vX.Y.Z [key-name]"

export GH_REPO="dhkey/Beacon"
scripts="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

[[ "$(gh release view "${tag}" --json isDraft --jq .isDraft)" == "true" ]] \
  || fail "${tag} is not a draft release"

commit="$(gh api "repos/${GH_REPO}/git/ref/tags/${tag}" --jq .object.sha)"
run="$(gh run list --workflow build-and-release.yml --branch master --event push --commit "${commit}" \
  --status completed --limit 1 --json databaseId --jq '.[0].databaseId // empty')"
[[ -n "${run}" ]] || fail "No finished build of ${tag} (${commit}) on master; wait for it"
# The run itself may have failed, because it could not sign the release.
built="$(gh api "repos/${GH_REPO}/actions/runs/${run}/jobs?filter=all" \
  --jq 'any(.jobs[]; .name == "Build Beacon" and .conclusion == "success")')"
[[ "${built}" == "true" ]] || fail "Run ${run} did not build ${tag}; rerun its failed jobs"

echo "Downloading ${tag}…"
gh run download "${run}" --name Beacon-build --dir "${work}/build"
gh release download "${tag}" --dir "${work}/release" \
  --pattern "Beacon-${tag}.zip" --pattern "Beacon-${tag}.dmg" --pattern "Beacon-${tag}.pkg"

# Anyone who can edit releases can replace a draft's packages, so they have to be the ones that the build produced.
for package in "Beacon-${tag}".{zip,dmg,pkg}; do
  cmp -s "${work}/build/${package}" "${work}/release/${package}" \
    || fail "${package} in the draft is not the one built by run ${run}"
done

zip="${work}/release/Beacon-${tag}.zip"
app="${work}/app/Beacon.app"
ditto -x -k "${zip}" "${work}/app"
codesign --verify --deep --strict "${app}"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${app}/Contents/Info.plist")"
identifier="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "${app}/Contents/Info.plist")"
[[ "v${version}" == "${tag}" ]] || fail "The app's version is ${version}"
[[ "${identifier}" == "com.dhkey.Beacon" ]] || fail "The app's bundle identifier is ${identifier}"
digest="$(shasum -a 256 "${zip}" | cut -d ' ' -f 1)"

previous="$(gh release view --json tagName --jq .tagName)"
echo
echo "Changes since ${previous}:"
gh api "repos/${GH_REPO}/compare/${previous}...${commit}" \
  --jq '.commits[] | "  \(.sha[0:7])  \(.author.login // .commit.author.name)  \(.commit.message | split("\n")[0])"'
echo
echo "Diff:     https://github.com/${GH_REPO}/compare/${previous}...${commit}"
echo "Build:    https://github.com/${GH_REPO}/actions/runs/${run}"
echo "SHA-256:  ${digest}"
echo "App:      ${app}"
echo
echo "Review the changes and, to try the app, quit Beacon and open the copy above."
read -r -p "Sign and publish Beacon ${tag}? [y/N] " answer
[[ "${answer}" == "y" || "${answer}" == "Y" ]] || fail "Not published; ${tag} is still a draft"

echo "macOS asks for your permission to use the signing key. Choose Allow, not Always Allow."
public_key="$("${scripts}/update-key.swift" sign "${zip}" "${key_name}")"
# Publishing a build that does not trust the key would leave its users without automatic updates.
grep -aqF -- "${public_key}" "${app}/Contents/MacOS/Beacon" \
  || fail "This build does not list ${public_key} in Updater.signingPublicKeys"

gh release upload "${tag}" "${zip}.sig" --clobber
uploaded="$(gh release view "${tag}" --json assets --jq ".assets[] | select(.name == \"Beacon-${tag}.zip\") | .digest")"
[[ "${uploaded}" == "sha256:${digest}" ]] || fail "The ZIP in the draft changed while it was being signed"
gh release edit "${tag}" --draft=false --latest
