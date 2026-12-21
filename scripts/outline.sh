#!/usr/bin/env bash
# Print headings/symbols with line numbers for outline-first, low-context reading.
# Usage: scripts/outline.sh FILE...
set -euo pipefail

if [[ $# -eq 0 ]]; then
    echo "usage: $0 FILE..." >&2
    exit 2
fi

pattern='^\s*(// -+|(export )?(async )?(function|class|interface|type|enum|def|struct) |(readonly )?(property|signal) )'
for file in "$@"; do
    if [[ ! -f "$file" ]]; then
        echo "error: not a file: $file" >&2
        exit 1
    fi
    if [[ "$file" == *.md ]]; then
        rg -n --no-heading --color never '^\s*#{1,3} ' "$file" || true
    fi
    rg -n --no-heading --color never "$pattern" "$file" || true
done
