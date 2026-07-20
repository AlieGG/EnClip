#!/bin/sh
set -eu

project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
bundle_arg=${1:-build/EnClip.app}

case "$bundle_arg" in
    /*) bundle_dir=$bundle_arg ;;
    *) bundle_dir="$project_dir/$bundle_arg" ;;
esac

test -d "$bundle_dir"
pkill -x EnClip 2>/dev/null || true
open "$bundle_dir"
