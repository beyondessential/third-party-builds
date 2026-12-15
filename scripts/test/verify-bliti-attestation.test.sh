#!/usr/bin/env bash
# Checks which keys verify-bliti-attestation.sh accepts and what it asks gh to
# verify, with a stand-in gh that records its arguments.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
verify="$here/verify-bliti-attestation.sh"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

mkdir "$work/bin"
cat > "$work/bin/gh" <<'GH'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$GH_ARGS"
exit "${GH_EXIT:-0}"
GH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH" GH_ARGS="$work/args"
: > "$work/pkg.deb"

accepts() { # <key> <expected ref>
  rm -f "$work/args"
  "$verify" "$1" "$work/pkg.deb" 2>/dev/null || { echo "FAIL: refused $1"; exit 1; }
  grep -qxF "https://github.com/beyondessential/bliti/.github/workflows/release.yml@$2" "$work/args" \
    || { echo "FAIL: $1 not pinned to the workflow at $2"; cat "$work/args"; exit 1; }
  grep -qxF "$2" "$work/args" || { echo "FAIL: $1 source ref not $2"; exit 1; }
  grep -qxF -- --deny-self-hosted-runners "$work/args" || { echo "FAIL: self-hosted runners allowed"; exit 1; }
  grep -qxF beyondessential/bliti "$work/args" || { echo "FAIL: repo not bliti"; exit 1; }
}

refuses() { # <key>
  rm -f "$work/args"
  if "$verify" "$1" "$work/pkg.deb" 2>/dev/null; then echo "FAIL: accepted $1"; exit 1; fi
  [ ! -e "$work/args" ] || { echo "FAIL: called gh for $1"; exit 1; }
}

accepts bliti/0.2.0/bliti-aarch64-0.2.0.deb refs/tags/v0.2.0
accepts bliti/0.2.0~rc.1/bliti-aarch64-0.2.0~rc.1.deb refs/tags/v0.2.0-rc.1
accepts bliti/10.20.30~beta.2.x/bliti-aarch64-10.20.30~beta.2.x.deb refs/tags/v10.20.30-beta.2.x

refuses bliti/0.2.0/bliti-aarch64-0.3.0.deb
refuses bliti/0.2.0/bliti-x86_64-0.2.0.deb
refuses bliti/latest/bliti-aarch64-0.2.0.deb
refuses bliti/0.2.0-rc.1/bliti-aarch64-0.2.0-rc.1.deb
refuses bliti/0.2.0/extra/bliti-aarch64-0.2.0.deb
refuses bestool/0.2.0/bliti-aarch64-0.2.0.deb
refuses 'bliti/0.2.0~rc 1/bliti-aarch64-0.2.0~rc 1.deb'

# A failed verification fails the script.
if GH_EXIT=1 "$verify" bliti/0.2.0/bliti-aarch64-0.2.0.deb "$work/pkg.deb" 2>/dev/null; then
  echo "FAIL: passed although gh refused"; exit 1
fi

echo "ALL PASS"
