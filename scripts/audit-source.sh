#!/bin/sh
set -eu

failed=0
audit_temp=$(mktemp -d /private/tmp/enclip-audit.XXXXXX)
trap 'rm -rf "$audit_temp"' EXIT HUP INT TERM
candidate_files="$audit_temp/candidates"
findings="$audit_temp/findings"
git ls-files --cached --others --exclude-standard >"$candidate_files"

tracked_forbidden=$(grep -E '(^|/)(\.DS_Store|build|\.build|DerivedData)(/|$)|\.(p12|pem|key|cer|crt|mobileprovision|sqlite|sqlite-shm|sqlite-wal)$' "$candidate_files" || true)
if [ -n "$tracked_forbidden" ]; then
    echo "forbidden generated or sensitive files are tracked:" >&2
    echo "$tracked_forbidden" >&2
    failed=1
fi

: >"$findings"
while IFS= read -r file; do
    [ -f "$file" ] || continue
    [ "$file" = "scripts/audit-source.sh" ] && continue
    grep -InE '/Users/[^/]+/|BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9_]{20,}' "$file" >>"$findings" || :
done <"$candidate_files"
if [ -s "$findings" ]; then
    cat "$findings"
    echo "possible personal path, private key, or credential found" >&2
    failed=1
fi

: >"$findings"
while IFS= read -r file; do
    case "$file" in
        Sources/*) grep -InE 'URLSession|NSURLConnection|NWConnection|Network\.framework' "$file" >>"$findings" || : ;;
    esac
done <"$candidate_files"
if [ -s "$findings" ]; then
    cat "$findings"
    echo "network-capable API reference found; update the privacy review before release" >&2
    failed=1
fi

if [ "$failed" -ne 0 ]; then
    exit 1
fi

echo "Source-tree privacy audit passed."
