#!/bin/sh
set -eu

failures=0

check_command() {
    if command -v "$1" >/dev/null 2>&1; then
        printf 'ok: %s\n' "$1"
    else
        printf 'missing: %s\n' "$1" >&2
        failures=$((failures + 1))
    fi
}

if [ "$(uname -s)" = "Darwin" ]; then
    echo "ok: macOS"
else
    echo "unsupported: EnClip requires macOS" >&2
    failures=$((failures + 1))
fi

check_command swift
check_command codesign
check_command security
check_command sqlite3
check_command xattr
check_command plutil

if command -v swift >/dev/null 2>&1; then
    swift --version | head -n 1
fi

if [ "$failures" -ne 0 ]; then
    echo "doctor found $failures missing or unsupported requirement(s)" >&2
    exit 1
fi

echo "EnClip build prerequisites are available."
