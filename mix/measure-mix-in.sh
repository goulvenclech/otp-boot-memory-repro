#!/bin/bash
# Runs inside an erlang image with /elixir (an Elixir checkout with the change, built) and /work.
# Builds a Mix release of N generated modules with and without the change; prints RSS after start.
# Usage, from the repro folder, with an Elixir checkout built in docker volume elixir-src:
#   docker run --rm --platform linux/arm64 --cpus 4 --memory 10g --network none -e LANG=C.UTF-8 \
#     -v elixir-src:/elixir -v mixwork:/work -v "$PWD":/repro:ro erlang:28 bash /repro/mix/measure-mix-in.sh 20000 40000
set -eu
export PATH=/elixir/bin:$PATH HOME=/work MIX_ENV=prod
cp /elixir/lib/mix/lib/mix/release.ex /work/release.with.ex
use() {
  if [ "$1" = off ]; then sed "/|> split_prim_loads()/d" /work/release.with.ex > /elixir/lib/mix/lib/mix/release.ex
  else cp /work/release.with.ex /elixir/lib/mix/lib/mix/release.ex; fi
  (cd /elixir && bin/elixirc lib/mix/lib/mix/release.ex -o lib/mix/ebin > /dev/null 2>&1)
}
echo "# $(uname -m) otp=$(cat /usr/local/lib/erlang/releases/*/OTP_VERSION) elixir=$(cat /elixir/VERSION) nproc=$(nproc)"
for N in "$@"; do
  P=/work/big_$N
  if [ ! -f $P/mix.exs ]; then
    (cd /work && mix new big_$N > /dev/null) && elixir /repro/mix/gen_mods.exs $P/src $N
  fi
  cd $P
  t=$(date +%s); mix compile > /dev/null; echo "N=$N compile_s=$(( $(date +%s) - t ))"
  for variant in off on; do
    use $variant
    mix release --overwrite --quiet > /dev/null
    R=_build/prod/rel/big_$N
    echo "N=$N mix=$variant primLoads=$(grep -c primLoad $R/releases/0.1.0/start.script) largest=$(/elixir/bin/elixir -e '{:ok, [{:script, _, i}]} = :file.consult(~c"'$R'/releases/0.1.0/start.script"); IO.write(Enum.max(for {:primLoad, m} <- i, do: length(m)))')"
    for rep in 1 2; do
      t0=$(date +%s.%N); $R/bin/big_$N daemon
      until $R/bin/big_$N pid > /dev/null 2>&1; do sleep 0.2; done
      t1=$(date +%s.%N); pid=$($R/bin/big_$N pid); sleep 3
      rss=$(awk '/VmRSS/{print $2}' /proc/$pid/status); hwm=$(awk '/VmHWM/{print $2}' /proc/$pid/status)
      echo "N=$N mix=$variant rep=$rep boot_s=$(awk "BEGIN{printf \"%.1f\", $t1 - $t0}") rss_mb=$((rss / 1024)) peak_mb=$((hwm / 1024))"
      $R/bin/big_$N stop > /dev/null; while kill -0 $pid 2>/dev/null; do sleep 0.2; done
    done
  done
done
use on
