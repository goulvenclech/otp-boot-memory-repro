#!/bin/sh
# Runs heuristics-in.sh in a container with no network. Needs docker and the official `erlang` images.
# Usage: heuristics.sh <work dir> <image> <platform> <mode> [arg]
# For a built OTP tree, set DOCKER_EXTRA and PRELUDE as for run.sh.
set -eu
WORK="$1"; IMAGE="$2"; PLATFORM="$3"; MODE="$4"; ARG="${5:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$WORK"
docker run --rm --platform "$PLATFORM" --cpus 4 --memory 10g --network none ${DOCKER_EXTRA:-} \
  -v "$HERE":/repro:ro -v "$WORK":/work "$IMAGE" bash -c "${PRELUDE:-true}; bash /repro/heuristics-in.sh $MODE $ARG" \
  2>&1 | tee "$WORK/heuristics-$MODE-$(echo "$IMAGE-$PLATFORM" | tr ':/' '__').txt"
