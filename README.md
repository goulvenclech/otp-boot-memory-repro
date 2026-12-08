# Memory held by prepared modules at boot

A synthetic reproducer for the RSS left after an embedded-mode boot that loads many modules in one `primLoad`. Every module is generated, and there is no application code. The scripts need Docker and use the official `erlang` images. Containers run with no network.

- `run.sh <work dir> <image> <platform> <funs per module> <N...>` builds a release of N generated modules with `systools:make_script/2`. It boots the release with `-mode embedded` twice, once as written and once with every `primLoad` cut into chunks of 500. For each boot it prints RSS, peak RSS, `erlang:memory()`, glibc `mallinfo2()` and arena-shaped maps, then the same figures after one `malloc_trim(0)`. It ends with `probe stage`, which prepares 2,000 modules in one process and then finishes them.
- `run-extra.sh <work dir> <image> <platform> <funs per module> <N>` runs after `run.sh` and reuses its modules. It does three repeats, tries the glibc tunables and chunk sizes from 50 to 5,000, and compares 40 applications loaded one by one against one merged batch.
- `summary.py <files>` prints one table row per boot.
- `results/` holds the raw output from 2026-12-08: Apple silicon, 4 CPUs per container, amd64 under Rosetta, and OTP built from source on arm64.
- `init-bounded-load-batches.patch` and `init_SUITE-prim_load_batches.patch` are the `init.erl` change and its test, on OTP master 008b125026.
- `spike-release-codeholder.patch` is an experiment that frees the JIT's CodeHolder right after codegen. It is not part of the PR.

Mount the scripts from a folder Docker can see, such as your home folder.
