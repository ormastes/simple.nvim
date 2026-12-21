#!/usr/bin/env bash
set -euo pipefail

RAW_TAG="${1:-${RELEASE_TAG:-}}"
PUBLISHED="${RELEASE_PUBLISHED:-false}"
ROOT_DIR="$(pwd)"
DIST_DIR="${ROOT_DIR}/dist"

METADATA="$(python3 - "$ROOT_DIR" "$RAW_TAG" <<'PY_META_EOF'
import re, shlex, sys
from pathlib import Path

root = Path(sys.argv[1])
raw_tag = sys.argv[2].strip()
manifest = root / "package.sdn"
if not manifest.is_file():
    raise SystemExit("ERROR: missing package.sdn")

lines = manifest.read_text(encoding="utf-8").splitlines()
in_pkg = False
in_entrypoints = False
pkg = {}
entrypoints = []

for line in lines:
    if not line.strip() or line.lstrip().startswith("#"):
        continue
    if re.match(r"^package\s*:\s*$", line):
        in_pkg = True
        in_entrypoints = False
        continue
    if not in_pkg:
        continue
    if not line.startswith((" ", "\t")):
        break
    if in_entrypoints:
        m_item = re.match(r"^\s{4,}-\s+(.+?)\s*$", line)
        if m_item:
            entrypoints.append(m_item.group(1).strip().strip('"\''))
            continue
        in_entrypoints = False
    m_kv = re.match(r"^\s{2}([A-Za-z0-9_]+)\s*:\s*(.*?)\s*$", line)
    if m_kv:
        k, v = m_kv.group(1), m_kv.group(2).strip().strip('"\'')
        if k == "entrypoints":
            in_entrypoints = True
        else:
            pkg[k] = v

name = pkg.get("name") or pkg.get("id") or ""
pkg_version = pkg.get("version", "")
license_id = pkg.get("license", "")
description = pkg.get("description", "")
if pkg.get("entrypoint"):
    entrypoints.insert(0, pkg["entrypoint"])

for field, val in [("name", name), ("version", pkg_version), ("license", license_id), ("description", description)]:
    if not val:
        raise SystemExit(f"ERROR: package.sdn missing required field '{field}'")

if not entrypoints:
    raise SystemExit("ERROR: package.sdn missing entrypoint/entrypoints")

for ep in entrypoints:
    ep_path = root / ep
    if not ep_path.is_file() or ep_path.stat().st_size == 0:
        raise SystemExit(f"ERROR: declared entrypoint missing or empty: {ep}")

if raw_tag:
    version = raw_tag[1:] if raw_tag.startswith("v") else raw_tag
    tag = raw_tag if raw_tag.startswith("v") else f"v{raw_tag}"
else:
    version = pkg_version
    tag = f"v{pkg_version}"

if not re.match(r"^[0-9A-Za-z][0-9A-Za-z._+-]*$", version):
    raise SystemExit(f"ERROR: invalid canonical version '{version}'")

if version != pkg_version:
    raise SystemExit(f"ERROR: release version '{version}' must match package.sdn version '{pkg_version}'")

prerelease = "true" if "-" in version else "false"
print(f"PKG_NAME={shlex.quote(name)}")
print(f"PKG_VERSION={shlex.quote(pkg_version)}")
print(f"PKG_LICENSE={shlex.quote(license_id)}")
print(f"VERSION={shlex.quote(version)}")
print(f"TAG_NAME={shlex.quote(tag)}")
print(f"PRERELEASE={shlex.quote(prerelease)}")
print(f"ENTRYPOINTS_LIST={shlex.quote('|'.join(entrypoints))}")
PY_META_EOF
)"
eval "$METADATA"

WORK_TMP="$(mktemp -d "${TMPDIR:-/tmp}/spk-build.XXXXXX")"
trap 'rm -rf "$WORK_TMP"' EXIT
STAGE_DIR="${WORK_TMP}/stage"
SCRATCH_DIR="${WORK_TMP}/cleanroom"
mkdir -p "$DIST_DIR" "$STAGE_DIR" "$SCRATCH_DIR/root"

python3 - "$ROOT_DIR" "$STAGE_DIR" <<'PY_STAGE_EOF'
import os, shutil, sys
from pathlib import Path

root = Path(sys.argv[1])
stage = Path(sys.argv[2])

EXCLUDE_DIRS = {".git", ".github", ".simple", "build", "target", "dist", "scripts"}
EXCLUDE_FILES = {".DS_Store", ".gitignore"}
EXCLUDE_SUFFIXES = (".smf", ".o", ".log", ".db")

for cur_dir, dirs, files in os.walk(root):
    rel_dir = Path(cur_dir).relative_to(root)
    dirs[:] = sorted(d for d in dirs if d not in EXCLUDE_DIRS)
    for fname in sorted(files):
        if fname in EXCLUDE_FILES or fname.endswith(EXCLUDE_SUFFIXES):
            continue
        src_path = Path(cur_dir) / fname
        dst_path = stage / rel_dir / fname
        dst_path.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src_path, dst_path)
PY_STAGE_EOF

SPK_NAME="${PKG_NAME}-${VERSION}-noarch.spk"
SHA_NAME="${SPK_NAME}.sha256"
SOURCE_COMMIT="$(git rev-parse HEAD 2>/dev/null || echo unknown)"
SOURCE_DATE_EPOCH="$(git log -1 --format=%ct 2>/dev/null || echo 0)"

rm -f "${DIST_DIR}/${SPK_NAME}" "${DIST_DIR}/${SHA_NAME}" "${DIST_DIR}/release-manifest.sdn"

(
  cd "$STAGE_DIR"
  LC_ALL=C find . -mindepth 1 -maxdepth 1 -printf '%f\n' | LC_ALL=C sort | tr '\n' '\0' | \
    tar --null --sort=name --mtime="@${SOURCE_DATE_EPOCH}" --owner=0 --group=0 --numeric-owner -cf - --files-from=- | \
    gzip -n -9 > "${DIST_DIR}/${SPK_NAME}"
)

(
  cd "$DIST_DIR"
  sha256sum "$SPK_NAME" > "$SHA_NAME"
)

SPK_SHA256="$(awk '{print $1}' "${DIST_DIR}/${SHA_NAME}")"
SPK_SIZE="$(wc -c < "${DIST_DIR}/${SPK_NAME}" | tr -d ' ')"

(
  cd "$DIST_DIR"
  sha256sum -c "$SHA_NAME"
)

tar -tzf "${DIST_DIR}/${SPK_NAME}" > "${SCRATCH_DIR}/tar_contents.txt"
FILE_COUNT="$(grep -cv '/$' "${SCRATCH_DIR}/tar_contents.txt" || true)"

if grep -Eq '(^|/)(\.git|build|target)(/|$)' "${SCRATCH_DIR}/tar_contents.txt"; then
  echo "ERROR: excluded directory (.git, build, target) found in ${SPK_NAME}" >&2
  exit 1
fi

tar -xzf "${DIST_DIR}/${SPK_NAME}" -C "${SCRATCH_DIR}/root"

[ -s "${SCRATCH_DIR}/root/package.sdn" ] || { echo "ERROR: package.sdn missing in clean-room extract" >&2; exit 1; }
[ -s "${SCRATCH_DIR}/root/README.md" ] || { echo "ERROR: README.md missing in clean-room extract" >&2; exit 1; }
if ! find "${SCRATCH_DIR}/root" -maxdepth 1 -type f -name 'LICENSE*' | grep -q .; then
  echo "ERROR: LICENSE* missing in clean-room extract" >&2
  exit 1
fi

IFS='|' read -r -a EPS <<< "$ENTRYPOINTS_LIST"
for ep in "${EPS[@]}"; do
  [ -s "${SCRATCH_DIR}/root/${ep}" ] || { echo "ERROR: entrypoint missing in clean-room extract: ${ep}" >&2; exit 1; }
done

cat <<MANIFEST_EOF > "${DIST_DIR}/release-manifest.sdn"
release_manifest:
  schema_version: 1
  package_name: ${PKG_NAME}
  package_version: ${PKG_VERSION}
  version: ${VERSION}
  tag: ${TAG_NAME}
  license: ${PKG_LICENSE}
  target: noarch
  artifact: ${SPK_NAME}
  checksum_file: ${SHA_NAME}
  sha256: ${SPK_SHA256}
  size_bytes: ${SPK_SIZE}
  file_count: ${FILE_COUNT}
  source_commit: ${SOURCE_COMMIT}
  source_date_epoch: ${SOURCE_DATE_EPOCH}
  prerelease: ${PRERELEASE}
  published: ${PUBLISHED}
MANIFEST_EOF

echo "=== Clean-room verification PASS ==="
echo "artifact: dist/${SPK_NAME} (${SPK_SIZE} bytes, ${FILE_COUNT} files)"
echo "sha256: ${SPK_SHA256}"
echo "manifest: dist/release-manifest.sdn"
echo "verified_entrypoints: ${ENTRYPOINTS_LIST}"

if [ -n "${GITHUB_OUTPUT:-}" ]; then
  {
    echo "version=${VERSION}"
    echo "tag=${TAG_NAME}"
    echo "prerelease=${PRERELEASE}"
    echo "spk_name=${SPK_NAME}"
    echo "sha_name=${SHA_NAME}"
    echo "artifact_name=${PKG_NAME}-${VERSION}-noarch"
  } >> "$GITHUB_OUTPUT"
fi
