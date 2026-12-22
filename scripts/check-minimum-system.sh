#!/usr/bin/env bash
# Fails if a built library needs a newer system than the documentation promises:
#
#   scripts/check-minimum-system.sh <library> <newest version it may need>
#
# The version is that of glibc for a .so, and of macOS for a .dylib. A machine that is recent enough, such as
# those of the CI, loads the library anyway: the tests alone cannot tell.
set -euo pipefail

library=$1
allowed=$2

case $library in
    *.so) needed=$(objdump -T "$library" | grep -oE 'GLIBC_[0-9.]+' | sed 's/GLIBC_//' | sort -V | tail -n 1) ;;
    *.dylib) needed=$(otool -l "$library" | awk '$1 == "minos" { print $2 }') ;;
    *) echo "$library: neither a .so nor a .dylib"; exit 2 ;;
esac

if [ -z "$needed" ]; then
    echo "$library: cannot tell which system it needs"
    exit 2
fi
echo "$library needs $needed, $allowed is allowed"
[ "$(printf '%s\n' "$needed" "$allowed" | sort -V | tail -n 1)" = "$allowed" ]
