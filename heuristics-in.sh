#!/bin/bash
# Where should a boot script be cut, and by what rule? Boots generated releases in embedded mode with
# primLoad chunks cut by module count or by .beam bytes, at 1, 2 and 4 schedulers, and prints RSS,
# peak RSS and boot time. Runs inside a container, called by heuristics.sh.
# Modes: heur (count and bytes sweep), sched (schedulers), timing [boot name], pr (erlang/otp#11933
# build: release-side chunks and -pa), patch (a build with the init change: one primLoad per app).
set -u
cd /tmp; erlc -o /tmp /repro/bigrel.erl /repro/multirel.erl /repro/probe.erl /repro/heur.erl
gcc -O2 -fPIC -shared -I/usr/local/lib/erlang/usr/include -o /tmp/probe_nif.so /repro/probe_nif.c
echo "# mode=$1 otp=$(cat /usr/local/lib/erlang/releases/*/OTP_VERSION) $(uname -m) $(ldd --version | head -1)"
boot() { label="$1"; shift; s=$(date +%s.%N); out=$("$@" -run probe after_boot 2>&1); e=$(date +%s.%N)
  echo "$out" | grep -E "^booted|load_failed|terminating|rror" | cut -c1-200 | sed "s/^/$label boot_s=$(awk "BEGIN{printf \"%.1f\", $e - $s}") /"; }
pool() { [ -d /work/pool-f$2 ] && [ $(ls /work/pool-f$2 | wc -l) -ge $1 ] || erl -noshell -pa /tmp -run bigrel pool /work/pool-f$2 $1 $2; }
mixed() { [ -d /work/pool-mix10 ] || erl -noshell -pa /tmp -run heur mixed_pool /work/pool-mix10 10000 /work/pool-f2 /work/pool-f32 5; }
rel() { erl -noshell -pa /tmp -run bigrel release $1 $2 $3 > /dev/null; }
case "$1" in
pr)
  pool 20000 8
  rel /tmp/r20 /work/pool-f8 20000
  PA=$(for d in /usr/local/lib/erlang/lib/kernel-*/ebin /usr/local/lib/erlang/lib/stdlib-*/ebin /tmp/r20/lib/*/ebin; do printf " -pa %s" $d; done)
  M=/tmp/multi; erl -noshell -pa /tmp -run multirel release $M /work/pool-f8 40 500 > /dev/null
  MPA=$(for d in /usr/local/lib/erlang/lib/kernel-*/ebin /usr/local/lib/erlang/lib/stdlib-*/ebin $M/lib/*/ebin; do printf " -pa %s" $d; done)
  for rep in 1 2; do
    for b in big big_c500; do boot "q2 n=20000 rep=$rep boot=$b pa=yes" erl -boot /tmp/r20/$b -mode embedded -noinput $PA; done
    boot "q2 n=20000 rep=$rep boot=big_c500 pa=no" erl -boot /tmp/r20/big_c500 -mode embedded -noinput
    for b in multi multi_merged; do boot "q2 apps=40x500 rep=$rep boot=$b pa=yes" erl -boot $M/$b -mode embedded -noinput $MPA; done
  done ;;
sched)
  pool 20000 8
  rel /tmp/r8 /work/pool-f8 20000
  erl -noshell -pa /tmp -run multirel rechunk /tmp/r8/big.boot /tmp/r8/big_c50.boot 50
  erl -noshell -pa /tmp -run multirel rechunk /tmp/r8/big.boot /tmp/r8/big_c2000.boot 2000
  for sch in 1 2 4; do for b in big big_c50 big_c500 big_c2000; do boot "q3 rel=r8 S=$sch boot=$b" erl +S $sch:$sch -boot /tmp/r8/$b -mode embedded -noshell; done; done ;;
timing)
  pool 20000 8; pool 10000 32
  rel /tmp/r8 /work/pool-f8 20000; rel /tmp/rl /work/pool-f32 10000
  B=${2:-big_c500}
  for r in r8 rl; do boot "t rel=$r boot=$B" erl -boot /tmp/$r/$B -mode embedded -noshell; done ;;
rerun)
  pool 20000 2; pool 10000 32; pool 20000 8; mixed
  erl -noshell -pa /tmp -run heur mean_size /work/pool-mix10
  rel /tmp/rm /work/pool-mix10 10000; rel /tmp/r8 /work/pool-f8 20000
  for kb in 2000 4000 8000; do erl -noshell -pa /tmp -run heur rechunk_bytes /tmp/rm/big.boot /tmp/rm/big_b$kb.boot $kb; done
  for b in big big_c500 big_b2000 big_b4000 big_b8000; do boot "q3 rel=rm boot=$b" erl -boot /tmp/rm/$b -mode embedded -noshell; done
  erl -noshell -pa /tmp -run multirel rechunk /tmp/r8/big.boot /tmp/r8/big_c50.boot 50
  erl -noshell -pa /tmp -run multirel rechunk /tmp/r8/big.boot /tmp/r8/big_c2000.boot 2000
  ls /tmp/r8/*.boot
  for sch in 1 2 4; do for b in big big_c50 big_c500 big_c2000; do boot "q3 rel=r8 S=$sch boot=$b" erl +S $sch:$sch -boot /tmp/r8/$b -mode embedded -noshell; done; done ;;
heur|patch)
  pool 20000 2; pool 10000 32; pool 20000 8; mixed
  for p in f2 f8 f32 mix10; do erl -noshell -pa /tmp -run heur mean_size /work/pool-$p; done
  rel /tmp/rl /work/pool-f32 10000; rel /tmp/rm /work/pool-mix10 10000; rel /tmp/r8 /work/pool-f8 20000
  if [ "$1" = patch ]; then
    for r in rl rm r8; do boot "q3 rel=$r boot=big init=500" erl -boot /tmp/$r/big -mode embedded -noshell; done
    exit 0
  fi
  for c in 100 250 500 1000 2000; do erl -noshell -pa /tmp -run multirel rechunk /tmp/rl/big.boot /tmp/rl/big_c$c.boot $c > /dev/null; done
  for kb in 2000 4000 8000; do erl -noshell -pa /tmp -run heur rechunk_bytes /tmp/rl/big.boot /tmp/rl/big_b$kb.boot $kb; erl -noshell -pa /tmp -run heur rechunk_bytes /tmp/rm/big.boot /tmp/rm/big_b$kb.boot $kb; erl -noshell -pa /tmp -run heur rechunk_bytes /tmp/r8/big.boot /tmp/r8/big_b$kb.boot $kb; done
  for b in big big_c100 big_c250 big_c500 big_c1000 big_c2000 big_b2000 big_b4000 big_b8000; do boot "q3 rel=rl boot=$b" erl -boot /tmp/rl/$b -mode embedded -noshell; done
  for b in big big_c500 big_b2000 big_b4000 big_b8000; do boot "q3 rel=rm boot=$b" erl -boot /tmp/rm/$b -mode embedded -noshell; done
  for b in big_b2000 big_b4000 big_b8000; do boot "q3 rel=r8 boot=$b" erl -boot /tmp/r8/$b -mode embedded -noshell; done
  erl -noshell -pa /tmp -run multirel rechunk /tmp/r8/big.boot /tmp/r8/big_c50.boot 50 > /dev/null
  erl -noshell -pa /tmp -run multirel rechunk /tmp/r8/big.boot /tmp/r8/big_c2000.boot 2000 > /dev/null
  for sch in 1 2 4; do for b in big big_c50 big_c500 big_c2000; do boot "q3 rel=r8 S=$sch boot=$b" erl +S $sch:$sch -boot /tmp/r8/$b -mode embedded -noshell; done; done ;;
esac
