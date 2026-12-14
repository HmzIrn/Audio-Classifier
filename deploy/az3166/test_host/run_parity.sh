#!/usr/bin/env bash
# Build and run the host parity harness (C firmware code vs MATLAB reference).
#
#   deploy/az3166/test_host/run_parity.sh
#
# Run it from the repository root after make_parity_fixtures.m has written
# deploy/az3166/test_host/fixtures/parity_reference.csv.
set -euo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$root"
mkdir -p build

cc="${CC:-gcc}"
"$cc" -O2 -std=c99 -Wall -Wextra \
    -I deploy/az3166/include -I deploy/az3166/test_host \
    deploy/az3166/src/az_dsp_portable.c \
    deploy/az3166/src/az_features.c \
    deploy/az3166/src/az_mlp.c \
    deploy/az3166/src/az_pipeline.c \
    deploy/az3166/test_host/main.c \
    deploy/az3166/test_host/wav_read.c \
    -lm -o build/az3166_parity

./build/az3166_parity deploy/az3166/test_host/fixtures/parity_reference.csv demo/samples
