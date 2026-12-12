#!/bin/sh
# Copies docs/wiki to the GitHub wiki. Create one page on github.com before the first run,
# because GitHub only sets up the wiki repository then. Pages removed here stay in the wiki.
set -eu
cd "$(dirname "$0")/.."
wiki=$(mktemp -d)
git clone -q "$(git remote get-url origin | sed 's/\.git$//').wiki.git" "$wiki"
cp -R docs/wiki/. "$wiki"
# Wiki pages link to each other without the file extension.
for page in "$wiki"/*.md; do
    sed -E -i '' 's/\]\(([A-Za-z-]+)\.md(#[a-z-]+)?\)/](\1\2)/g' "$page"
done
git -C "$wiki" config user.name "$(git config user.name)"
git -C "$wiki" config user.email "$(git config user.email)"
git -C "$wiki" add -A
if git -C "$wiki" diff --cached --quiet; then
    echo "Wiki is up to date."
else
    git -C "$wiki" commit -q -m "Update from docs/wiki"
    git -C "$wiki" push -q
    echo "Wiki updated."
fi
