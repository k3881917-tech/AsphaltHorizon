#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -O -whole-module-optimization CoreEngine/{Math,Mesh,Race,Camera}.swift Vehicles/{Workshop,Assembly}.swift WorldStreaming/*.swift Physics/*.swift Tests/main.swift -o "$tmp/check"
"$tmp/check" "$@"
