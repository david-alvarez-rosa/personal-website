#!/usr/bin/env bash
set -euo pipefail

BASE_URL="https://david.alvarezrosa.com"
SUBMIT="https://isocpp.org/blog/suggest"

latest_published() {
  local dir now f d e
  dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../content/posts" && pwd)"
  now=$(date +%s)
  for f in "$dir"/*.md; do
    [[ "$(basename "$f")" == _index.md ]] && continue
    grep -q '^draft = false' "$f" || continue
    d=$(grep -m1 '^date = ' "$f" | sed -E 's/^date = //')
    e=$(date -d "$d" +%s 2>/dev/null) || continue
    (( e <= now )) && printf '%s\t%s\n' "$e" "$f"
  done | sort -rn | head -1 | cut -f2-
}

if [[ $# -ge 1 ]]; then
  src="$1"
else
  src="$(latest_published)"
  [[ -n "$src" ]] || { echo "No published post found." >&2; exit 1; }
  echo "Defaulting to latest published post: $src" >&2
fi
slug="$(basename "$src" .md)"
url="${BASE_URL}/posts/${slug}/"
out="${TMPDIR:-/tmp}/isocpp-${slug}.html"

title=$(grep -m1 '^title = ' "$src" | sed -E 's/^title = "(.*)"/\1/')
subtitle=$(grep -m1 '^subtitle = ' "$src" | sed -E 's/^subtitle = "(.*)"/\1/' || true)
author=$(grep -m1 '^author = ' "$src" | sed -E 's/^author = \["([^"]*)".*/\1/')

excerpt=$(awk 'NR==1 && /^\+\+\+/ {f=1; next} f && /^\+\+\+/ {f=0; next}
               f {next}
               /^## / {exit}
               /^<figure/ {h="</figure>"} /^<style/ {h="</style>"}
               h {if (index($0, h)) h=""; next}
               /\{\{</ {next}
               {print}' "$src" \
  | sed -E "s/\[\^fn:[0-9]+\]//g; s#\]\(/#](${BASE_URL}/#g")

{
  printf '%s\n\n' "$subtitle"
  printf '> ### [%s](%s)\n>\n> by %s\n\n' "$title" "$url" "$author"
  printf 'From the article:\n\n'
  sed 's/^/> /' <<<"$excerpt"
} | pandoc --from=markdown-auto_identifiers --to=html --syntax-highlighting=none --wrap=none -o "$out"

if command -v xclip >/dev/null; then
  xclip -selection clipboard < "$out"
  echo "Copied the post HTML to clipboard." >&2
fi
command -v firefox >/dev/null && firefox "$SUBMIT" >/dev/null 2>&1 &

echo "Title:      $title -- $author" >&2
echo "Categories: News, Articles & Books" >&2
echo "HTML:       $out" >&2
echo >&2
echo "Sign in, paste the HTML in the editor's source view, and pick a level tag." >&2
