#!/bin/sh
# fetch-corpus.sh - materialise the manifest-scoped corpus from the pinned
# corpus repository and verify every file against its provenance row.
#
# Contract (requirements R37, R40):
#   - one file per distinct manifest path, corpus-relative layout preserved;
#   - the target directory holds exactly those files and is gitignored;
#   - every file's sha256 is checked against corpus/PROVENANCE.md at the pin;
#   - a digest mismatch, a missing file, a path with no provenance row, a
#     non-gitignored target or an unreachable pin is a failure naming the
#     file and the defect;
#   - a second run without network succeeds from the cache.
#
# Environment:
#   QUINT_CORPUS_REPO      corpus repository URL (default: the published one)
#   QUINT_CORPUS_PIN       commit to materialise (default: the pinned commit)
#   QUINT_CORPUS_MANIFEST  manifest path (default: test/corpus/manifest.json)
#   QUINT_CORPUS_DIR       materialisation directory (default: .corpus)
#   QUINT_CORPUS_CACHE     cached clone directory (default: .corpus-cache)
#
# Licence: AGPL-3.0-or-later; see README.md.
set -u

REPO="${QUINT_CORPUS_REPO:-https://github.com/Mimosa-Grove/quint-corpus.git}"
PIN="${QUINT_CORPUS_PIN:-a6ddb6445003727dbdcdf76aa6067dc7ba9399f7}"
MANIFEST="${QUINT_CORPUS_MANIFEST:-test/corpus/manifest.json}"
TARGET="${QUINT_CORPUS_DIR:-.corpus}"
CACHE="${QUINT_CORPUS_CACHE:-.corpus-cache}"

fail() {
  echo "fetch-corpus: $*" >&2
  exit 1
}

STAGE="$(mktemp -d)"
cleanup() { rm -rf "$STAGE"; }
trap cleanup EXIT

# 1. The target must be covered by the repository's ignore rules: a first run
#    that would leave corpus bytes in the tracked tree is refused up front.
mkdir -p "$TARGET" || fail "cannot create the target directory $TARGET"
if ! git check-ignore -q -- "$TARGET"; then
  fail "the target $TARGET is not gitignored; add it to .gitignore or set QUINT_CORPUS_DIR to an ignored path"
fi

# 2. The cached clone. The pinned commit is the only accepted revision.
if [ ! -d "$CACHE/.git" ]; then
  git clone --quiet --no-checkout "$REPO" "$CACHE" ||
    fail "cannot clone $REPO into $CACHE"
fi
if ! git -C "$CACHE" cat-file -e "$PIN^{commit}" 2>/dev/null; then
  git -C "$CACHE" fetch --quiet origin "$PIN" ||
    fail "cannot fetch the pinned commit $PIN from $REPO"
fi
if ! git -C "$CACHE" cat-file -e "$PIN^{commit}" 2>/dev/null; then
  fail "the pinned commit $PIN is not reachable in $CACHE"
fi

# 3. Export the pinned corpus tree. The export is local, so a second run needs
#    no network.
mkdir -p "$STAGE/tree" || fail "cannot create the export directory"
git -C "$CACHE" archive "$PIN" corpus | tar -x -C "$STAGE/tree" ||
  fail "cannot export corpus/ from $PIN"
CORPUS="$STAGE/tree/corpus"
PROVENANCE="$CORPUS/PROVENANCE.md"
[ -f "$PROVENANCE" ] || fail "the pinned tree carries no corpus/PROVENANCE.md"
[ -f "$MANIFEST" ] || fail "the manifest $MANIFEST is absent"

# 4. The distinct manifest paths, in a stable order. The match list is a
#    temporary file: process substitution is a bash extension and a bashism
#    defeats the POSIX shell the suite invokes.
PATHS="$STAGE/paths"
MATCHES="$STAGE/paths.raw"
: > "$PATHS"
if ! grep -o '"path" *: *"[^"]*"' "$MANIFEST" > "$MATCHES"; then
  fail "the manifest $MANIFEST carries no path field"
fi
while IFS= read -r line; do
  value="${line#*:}"
  value="${value#*\"}"
  value="${value%\"}"
  [ -n "$value" ] && printf '%s\n' "$value" >> "$PATHS"
done < "$MATCHES"
sort -u "$PATHS" -o "$PATHS" || fail "cannot order the manifest paths"

# 5. One file per path, each verified against its provenance row. The SHA-256
#    tool is resolved once: GNU coreutils ship sha256sum, macOS ships shasum
#    and FreeBSD ships sha256. A missing tool is a named failure, never an
#    empty digest.
if command -v sha256sum >/dev/null 2>&1; then
  DIGEST_CMD="sha256sum"
elif command -v shasum >/dev/null 2>&1; then
  DIGEST_CMD="shasum -a 256"
elif command -v sha256 >/dev/null 2>&1; then
  DIGEST_CMD="sha256"
else
  fail "no SHA-256 tool found: tried sha256sum, shasum -a 256 and sha256"
fi
STAGED="$STAGE/materialised"
mkdir -p "$STAGED"
COUNT=0
while IFS= read -r path; do
  [ -n "$path" ] || continue
  source_file="$CORPUS/$path"
  if [ ! -f "$source_file" ]; then
    fail "$path: present in the manifest and absent from the corpus tree at $PIN"
  fi
  rowline="$(grep -m1 -F "| $path |" "$PROVENANCE")"
  if [ -z "$rowline" ]; then
    fail "$path: present in the manifest and absent from PROVENANCE.md"
  fi
  digest="$(printf '%s\n' "$rowline" | grep -m1 -o '`[0-9a-f]\{64\}`' | tr -d '`')"
  if [ -z "$digest" ]; then
    fail "$path: its provenance row carries no sha256 digest"
  fi
  actual="$($DIGEST_CMD "$source_file" | grep -m1 -o '[0-9a-f]\{64\}')"
  if [ -z "$actual" ]; then
    fail "$path: the SHA-256 tool produced no digest"
  fi
  if [ "$actual" != "$digest" ]; then
    fail "$path: digest $actual does not match the provenance row $digest"
  fi
  mkdir -p "$STAGED/$(dirname "$path")" || fail "$path: cannot create its directory"
  cp "$source_file" "$STAGED/$path" || fail "$path: cannot copy"
  COUNT=$((COUNT + 1))
done < "$PATHS"

[ "$COUNT" -gt 0 ] || fail "the manifest $MANIFEST scopes no file"

# 6. Replace the target so it holds exactly the verified files.
rm -rf "$TARGET" || fail "cannot clear $TARGET"
mkdir -p "$TARGET" || fail "cannot recreate $TARGET"
cp -R "$STAGED/." "$TARGET/" || fail "cannot install the corpus into $TARGET"

echo "fetch-corpus: $COUNT files verified at $PIN into $TARGET"
