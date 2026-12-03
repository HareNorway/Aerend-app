#!/usr/bin/env bash
# Insights plan Q6: write PACKAGE_HASH for this copy of aerend_insights and copy the package to the other app repos.
#   packages/aerend_insights/tool/sync.sh            # from any of the three repos
# The three repos sit side by side under d:/work/hare (aerend-app/Aerend-app, Hare-Store, Hare-Driver).
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
cd "$here"
flutter test --no-pub test/package_hash_test.dart >/dev/null 2>&1 || true
dart run tool/hash.dart > PACKAGE_HASH
echo "PACKAGE_HASH $(cat PACKAGE_HASH)"
# The folder that holds the three repos: walk up until Hare-Store is beside us.
root="$here"
while [ "$root" != "/" ] && [ ! -d "$root/Hare-Store/.git" ]; do root="$(dirname "$root")"; done
[ -d "$root/Hare-Store/.git" ] || { echo "cannot find the app repos above $here" >&2; exit 1; }
for repo in "aerend-app/Aerend-app" "Hare-Store" "Hare-Driver"; do
  # Only into a real checkout; never create a repo folder.
  [ -d "$root/$repo/.git" ] || { echo "skip $repo: not a checkout" >&2; continue; }
  dest="$root/$repo/packages/aerend_insights"
  [ "$(cd "$dest" 2>/dev/null && pwd -P)" = "$(cd "$here" && pwd -P)" ] && continue
  mkdir -p "$dest"
  for part in lib test tool pubspec.yaml PACKAGE_HASH .gitignore README.md; do
    [ -e "$here/$part" ] || continue
    rm -rf "${dest:?}/$part"
    cp -R "$here/$part" "$dest/$part"
  done
  echo "synced → $repo"
done
