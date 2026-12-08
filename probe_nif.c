/* mallinfo2() and malloc_trim(0) for probe.erl (glibc only). */
#include <erl_nif.h>
#include <malloc.h>
static ERL_NIF_TERM minfo(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    struct mallinfo2 m = mallinfo2();
    return enif_make_tuple4(env, enif_make_uint64(env, m.arena), enif_make_uint64(env, m.uordblks),
                            enif_make_uint64(env, m.fordblks), enif_make_uint64(env, m.hblkhd));
}
static ERL_NIF_TERM trim(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    return enif_make_int(env, malloc_trim(0));
}
static ErlNifFunc funcs[] = {{"minfo", 0, minfo}, {"trim", 0, trim}};
ERL_NIF_INIT(probe, funcs, NULL, NULL, NULL, NULL)
