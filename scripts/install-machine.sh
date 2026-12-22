#!/usr/bin/env bash
set -euo pipefail

# Machine-specific setup: runs every script in machines/<model>/, where <model> is the
# DMI product version ("ThinkPad X230" -> thinkpad-x230). Other models do nothing.
# Arguments (--enable/--disable) pass through to each script.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
product="${MACHINE_PRODUCT:-$(cat /sys/class/dmi/id/product_version 2>/dev/null || true)}"
model="$(printf '%s' "$product" | tr '[:upper:] ' '[:lower:]-')"
dir="$ROOT/machines/$model"

if [[ -z "$model" || ! -d "$dir" ]]; then
    printf 'No machine-specific setup for "%s".\n' "${product:-unknown}"
    exit 0
fi
printf 'Machine-specific setup for %s:\n' "$product"
for script in "$dir"/*.sh; do
    "$script" "$@"
done
