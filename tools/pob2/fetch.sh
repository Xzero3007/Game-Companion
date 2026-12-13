#!/bin/sh
# Fetches Path of Building Community (PoE 2)'s Lua engine and data for the
# build planner (src/pob_engine.rs): only the Lua sources, the data and the
# tree files of one pinned release, from github.com (a sparse, blob-less
# clone; the commit id pins every byte). Images and textures are left out.
#
#   tools/pob2/fetch.sh [dest]      (default: target/pob2)
#
# A new PoB release: change TAG and COMMIT below (`git ls-remote --tags
# https://github.com/PathOfBuildingCommunity/PathOfBuilding-PoE2`), run
# `cargo test pob_engine`, and note it in docs/notes/poe2.md.
#
# Pinned now: PoB's dev branch of 2026-12-12, not a release. v0.25.0 (the
# last release) has the 1.0 tree but neither the 1.0 gems (traps,
# Shadowstep, Shade and Darkness skills) nor the 1.0 item bases and mod
# ranges. Go back to a release tag once one has them.
set -eu
TAG=dev-2026-12-12
COMMIT=868135ae474ee4014a32e3bd6a4a1d7a6e1ad4e9
REPO=https://github.com/PathOfBuildingCommunity/PathOfBuilding-PoE2.git

root=$(cd "$(dirname "$0")/../.." && pwd)
dest=${1:-$root/target/pob2}
if [ -f "$dest/VERSION" ] && [ "$(cat "$dest/VERSION")" = "$TAG $COMMIT" ]; then
    exit 0
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git init -q "$work/pob"
cd "$work/pob"
git remote add origin "$REPO"
git config core.sparseCheckout true
cat > .git/info/sparse-checkout <<'LIST'
/LICENSE.md
/runtime/lua/
/src/*.lua
/src/Classes/
/src/Modules/
/src/Data/
!/src/Data/**/*.zst
/src/TreeData/*/*.lua
LIST
git fetch -q --depth 1 --filter=blob:none origin "$COMMIT"
git checkout -q FETCH_HEAD
[ "$(git rev-parse HEAD)" = "$COMMIT" ] || { echo "fetch.sh: wrong commit" >&2; exit 1; }
rm -rf "$dest.new"
mkdir -p "$dest.new"
cp -r LICENSE.md runtime src "$dest.new/"
echo "$TAG $COMMIT" > "$dest.new/VERSION"
rm -rf "$dest"
mv "$dest.new" "$dest"
echo "Path of Building $TAG in $dest"
