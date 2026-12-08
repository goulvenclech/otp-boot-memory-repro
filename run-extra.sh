#!/bin/sh
# Extra runs on one image, after run.sh has written the module pool to <work dir>/pool-f<funs>:
# glibc tunables on a one-batch boot, chunk sizes, and many applications loaded per application
# against all of them in one batch.
# Usage: run-extra.sh <work dir> <image> <platform> <funs per module> <N>
set -eu
WORK="$1"; IMAGE="$2"; PLATFORM="$3"; FUNS="$4"; N="$5"
HERE="$(cd "$(dirname "$0")" && pwd)"
TAG=${TAG_PREFIX:-}$(echo "extra-$IMAGE-$PLATFORM-f$FUNS-n$N" | tr ':/' '__')
# DOCKER_EXTRA: more docker run arguments; PRELUDE: shell run first (both optional, for built trees).
docker run --rm --platform "$PLATFORM" --cpus 4 --memory 10g --network none ${DOCKER_EXTRA:-} \
  -v "$HERE":/repro:ro -v "$WORK":/work "$IMAGE" bash -c '
'"${PRELUDE:-true}"'
set -eu; FUNS='"$FUNS"'; N='"$N"'
cd /tmp; erlc -o /tmp /repro/bigrel.erl /repro/multirel.erl /repro/probe.erl
gcc -O2 -fPIC -shared -I/usr/local/lib/erlang/usr/include -o /tmp/probe_nif.so /repro/probe_nif.c
echo "# $(uname -m) $(ldd --version | head -1) otp=$(cat /usr/local/lib/erlang/releases/*/OTP_VERSION) nproc=$(nproc)"
POOL=/work/pool-f$FUNS; R=/tmp/rel-$N
erl -noshell -pa /tmp -run bigrel release $R $POOL $N > /dev/null
boot() { label="$1"; shift; s=$(date +%s.%N); out=$(env "$@" -run probe after_boot 2>&1); e=$(date +%s.%N)
  echo "$out" | sed "s/^/$label boot_s=$(awk "BEGIN{printf \"%.1f\", $e - $s}") /"; }
for rep in 1 2 3; do
  boot "n=$N rep=$rep boot=big" erl -boot $R/big -mode embedded -noshell
  boot "n=$N rep=$rep boot=big_c500" erl -boot $R/big_c500 -mode embedded -noshell
done
boot "n=$N env=MALLOC_ARENA_MAX=1 boot=big" MALLOC_ARENA_MAX=1 erl -boot $R/big -mode embedded -noshell
boot "n=$N env=MALLOC_ARENA_MAX=2 boot=big" MALLOC_ARENA_MAX=2 erl -boot $R/big -mode embedded -noshell
boot "n=$N env=trim_threshold=131072 boot=big" GLIBC_TUNABLES=glibc.malloc.trim_threshold=131072 erl -boot $R/big -mode embedded -noshell
boot "n=$N env=trim_threshold=131072,mmap_threshold=131072 boot=big" GLIBC_TUNABLES=glibc.malloc.trim_threshold=131072:glibc.malloc.mmap_threshold=131072 erl -boot $R/big -mode embedded -noshell
for c in 50 100 1000 2000 5000; do
  erl -noshell -pa /tmp -run multirel rechunk $R/big.boot $R/big_c$c.boot $c
  boot "n=$N boot=big_c$c" erl -boot $R/big_c$c -mode embedded -noshell
done
M=/tmp/multi; erl -noshell -pa /tmp -run multirel release $M $POOL $((N / 500)) 500
for b in multi multi_merged; do boot "n=$N apps=$((N / 500))x500 boot=$b" erl -boot $M/$b -mode embedded -noshell; done
' 2>&1 | tee "$WORK/$TAG.txt"
