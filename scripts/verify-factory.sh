#!/usr/bin/env bash
set -euo pipefail

image=${1:?usage: bash verify-factory.sh factory.bin}
kernel_limit=$((6 * 1024 * 1024))
image_limit=$((kernel_limit + 60 * 1024 * 1024))

size=$(wc -c < "$image")
if ((size <= kernel_limit || size > image_limit)); then
    printf 'Invalid image size: %s bytes\n' "$size" >&2
    exit 1
fi

fit_header=$(od -An -N4 -tx1 "$image" | tr -d '[:space:]')
fit_size_hex=$(od -An -j4 -N4 -tx1 "$image" | tr -d '[:space:]')
root_header=$(od -An -j"$kernel_limit" -N4 -tx1 "$image" | tr -d '[:space:]')
if [[ $fit_header != d00dfeed || $root_header != 68737173 ]] ||
    ((16#$fit_size_hex < 40 || 16#$fit_size_hex > kernel_limit)); then
    printf 'Invalid FIT or SquashFS layout for RE-CS-03\n' >&2
    exit 1
fi

printf 'FIT %d bytes; SquashFS offset %d; image %d bytes\n' \
    "$((16#$fit_size_hex))" "$kernel_limit" "$size"
