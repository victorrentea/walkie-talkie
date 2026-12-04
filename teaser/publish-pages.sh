#!/bin/bash
# Publish the teaser to GitHub Pages:  teaser/publish-pages.sh [cut.mp4]   (default: the newest teaser/out/teaser-vN.mp4)
#
# https://victorrentea.github.io/walkie-talkie/teaser.mp4 is what the README's Features table links
# to (`…/teaser.mp4#t=63` starts at 1:03). The branch `gh-pages` is ONE orphan commit — the mp4, a
# player page (teaser/pages/index.html), .nojekyll, a README — and this script replaces it whole
# (force push), so the repository never keeps an old cut. Built with plumbing in a temporary index:
# the working tree and the branch checked out are not touched.
#
# After it: re-derive the README table's times (teaser/CLAUDE.md) and check two of the links.
set -euo pipefail
cd "$(dirname "$0")/.."
cut="${1:-$(ls teaser/out/teaser-v*.mp4 | grep -Ev -- '-(720p|labels)\.mp4$' | sort -V | tail -1)}"
[ -f "$cut" ] || { echo "no such cut: $cut" >&2; exit 1; }
echo "publishing $cut ($(du -h "$cut" | cut -f1))"
export GIT_INDEX_FILE="$(mktemp -u)"
trap 'rm -f "$GIT_INDEX_FILE"' EXIT
add() { git update-index --add --cacheinfo "100644,$(git hash-object -w "$1"),$2"; }
add "$cut" teaser.mp4
add teaser/pages/index.html index.html
add teaser/pages/README.md README.md
add /dev/null .nojekyll
tree=$(git write-tree)
commit=$(git commit-tree "$tree" -m "The teaser, as GitHub Pages serves it: $(basename "$cut")

One commit, replaced whole by teaser/publish-pages.sh on master.")
git push --force origin "$commit:refs/heads/gh-pages"
echo "pushed $commit — https://victorrentea.github.io/walkie-talkie/ (Pages rebuilds in about a minute)"
