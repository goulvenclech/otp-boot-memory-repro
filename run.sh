#!/bin/sh
# Synthetic reproducer: RSS after an embedded-mode boot, one primLoad per application (what systools
# writes) against the same boot script cut into chunks of 500 modules. No application code: the
# modules are generated. Needs docker; pulls the official `erlang` images; containers run with no network.
# Usage: run.sh <work dir> <image> <platform> <funs per module> <N...>
set -eu
WORK="$1"; IMAGE="$2"; PLATFORM="$3"; FUNS="$4"; shift 4
HERE="$(cd "$(dirname "$0")" && pwd)"
TAG=${TAG_PREFIX:-}$(echo "$IMAGE-$PLATFORM-f$FUNS" | tr ':/' '__')
mkdir -p "$WORK"
# DOCKER_EXTRA: more docker run arguments; PRELUDE: shell run first (both optional, for built trees).
docker run --rm --platform "$PLATFORM" --cpus 4 --memory 10g --network none ${DOCKER_EXTRA:-} \
  -v "$HERE":/repro:ro -v "$WORK":/work "$IMAGE" bash -c '
'"${PRELUDE:-true}"'
set -eu; FUNS='"$FUNS"'; TAG='"$TAG"'
cd /tmp; erlc -o /tmp /repro/bigrel.erl /repro/probe.erl
gcc -O2 -fPIC -shared -I/usr/local/lib/erlang/usr/include -o /tmp/probe_nif.so /repro/probe_nif.c
echo "# $(uname -m) $(ldd --version | head -1) otp=$(cat /usr/local/lib/erlang/releases/*/OTP_VERSION) nproc=$(nproc)"
MAX=0; for n in '"$*"'; do [ $n -gt $MAX ] && MAX=$n; done
POOL=/work/pool-f$FUNS
[ -f $POOL/m_$MAX.beam ] || erl -noshell -pa /tmp -run bigrel pool $POOL $MAX $FUNS
for n in '"$*"'; do
  R=/work/rel-$n; erl -noshell -pa /tmp -run bigrel release $R $POOL $n > /dev/null
  for b in big big_c500; do
    s=$(date +%s.%N)
    out=$(erl -boot $R/$b -mode embedded -noshell -run probe after_boot 2>&1)
    e=$(date +%s.%N)
    echo "$out" | sed "s/^/n=$n boot=$b boot_s=$(awk "BEGIN{printf \"%.1f\", $e - $s}") /"
  done
done
erl -noshell -pa /tmp -run probe stage $POOL 2000 | sed "s/^/stage n=2000 /"
' 2>&1 | tee "$WORK/$TAG.txt"
