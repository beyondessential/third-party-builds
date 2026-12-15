#!/usr/bin/env bash
# Check a bliti package's build provenance before it is signed into the repo.
#
# bliti's release workflow uploads with the same role as bestool, into the same
# bucket, so the role alone does not show that a file under bliti/ came from a
# bliti release. Every Iti trusts the repo's key, and bliti installs as root, so
# a package is only published once GitHub's attestation shows these exact bytes
# were built by bliti's release workflow, on a GitHub-hosted runner, from the
# tag for the version the key names.
#
# The key is bliti/<version>/bliti-aarch64-<version>.deb, <version> being the
# package's version: the daemon's, with the `-` that opens a pre-release written
# as `~` (bliti's packaging/deb/version.sh). The tag is v<daemon version>, so
# 0.2.0~rc.1 is checked against refs/tags/v0.2.0-rc.1.
#
# Usage: verify-bliti-attestation.sh <s3-key> <downloaded-deb>
# Needs gh, authenticated (GH_TOKEN), to fetch the attestation.
set -euo pipefail

key=${1:?usage: verify-bliti-attestation.sh <s3-key> <deb>}
deb=${2:?usage: verify-bliti-attestation.sh <s3-key> <deb>}

REPO=beyondessential/bliti
WORKFLOW=.github/workflows/release.yml

fail() { echo "bliti attestation: $key: $*" >&2; exit 1; }

version_re='[0-9]+\.[0-9]+\.[0-9]+(~[0-9A-Za-z.]+)?'
if [[ ! $key =~ ^bliti/($version_re)/bliti-aarch64-($version_re)\.deb$ ]]; then
  fail "not named bliti/<version>/bliti-aarch64-<version>.deb"
fi
version=${BASH_REMATCH[1]}
[ "${BASH_REMATCH[3]}" = "$version" ] || fail "directory and file name give different versions"

ref="refs/tags/v${version/\~/-}"
[ -f "$deb" ] || fail "no file at $deb"
command -v gh >/dev/null || fail "gh is not installed"

# --cert-identity pins the signer workflow and the ref it ran from in one exact
# match on the certificate's SAN; --source-ref pins the ref of the source the
# build checked out as well.
if ! gh attestation verify "$deb" \
    --repo "$REPO" \
    --cert-identity "https://github.com/$REPO/$WORKFLOW@$ref" \
    --source-ref "$ref" \
    --deny-self-hosted-runners >&2; then
  fail "no attestation from $REPO/$WORKFLOW at $ref on a GitHub-hosted runner"
fi
echo "bliti attestation: $key: verified ($REPO/$WORKFLOW@$ref)" >&2
