-module(probe).
-export([after_boot/0, stage/1, minfo/0, trim/0]).
-nifs([minfo/0, trim/0]).
%% after_boot: run with -run probe after_boot once the boot script has loaded everything.
%% Prints RSS, what the VM reports, glibc's own view (mallinfo2), the arena-shaped maps,
%% then the same after one malloc_trim(0).
after_boot() ->
    nif(), erlang:garbage_collect(), timer:sleep(1000),
    report(booted), trim(), timer:sleep(200), report(trimmed), halt().
%% stage([Dir, N]): prepare N modules of Dir one by one with erlang:prepare_loading,
%% then finish them in one erlang:finish_loading, printing glibc in-use bytes along the way.
stage([Dir, NStr]) ->
    nif(), N = list_to_integer(NStr),
    Mods = lists:sublist(lists:sort([filename:basename(F, ".beam") || F <- filelib:wildcard(filename:join(Dir, "m_*.beam"))]), N),
    Bins = [{list_to_atom(M), element(2, {ok, _} = file:read_file(filename:join(Dir, M ++ ".beam")))} || M <- Mods],
    report(before_prepare),
    Prepared = [erlang:prepare_loading(M, B) || {M, B} <- Bins],
    report(prepared),
    ok = erlang:finish_loading(Prepared),
    report(finished),
    erlang:garbage_collect(), timer:sleep(500), report(finished_gc),
    trim(), report(trimmed), halt().
nif() ->
    Path = filename:join(os:getenv("PROBE_NIF_DIR", "/tmp"), "probe_nif"),
    case erlang:load_nif(Path, 0) of ok -> ok; {error, {reload, _}} -> ok; E -> io:format("no nif: ~p~n", [E]) end.
minfo() -> erlang:nif_error(not_loaded).
trim() -> erlang:nif_error(not_loaded).
report(Tag) ->
    M = erlang:memory(),
    {Arena, InUse, Free, Mmapped} = try minfo() catch _:_ -> {0, 0, 0, 0} end,
    {ArenaMaps, ArenaMB} = arena_maps(),
    io:format("~p modules=~p rss_mb=~.1f peak_rss_mb=~.1f vm_total_mb=~.1f vm_code_mb=~.1f glibc_heap_mb=~.1f glibc_inuse_mb=~.1f glibc_free_mb=~.1f glibc_mmap_mb=~.1f arena_maps=~p arena_rss_mb=~.1f~n",
              [Tag, length(erlang:loaded()), rss("VmRSS") / 1.0e6, rss("VmHWM") / 1.0e6, mb(total, M), mb(code, M),
               Arena / 1.0e6, InUse / 1.0e6, Free / 1.0e6, Mmapped / 1.0e6, ArenaMaps, ArenaMB]).
mb(K, M) -> proplists:get_value(K, M) / 1.0e6.
rss(Key) ->
    {ok, S} = file:read_file("/proc/self/status"),
    {match, [Kb]} = re:run(S, Key ++ ":\\s+(\\d+) kB", [{capture, all_but_first, list}]),
    list_to_integer(Kb) * 1024.
%% Private writable anonymous maps starting on a 64 MiB boundary: how glibc lays out its non-main arenas.
arena_maps() ->
    {ok, B} = file:read_file("/proc/self/smaps"),
    {_, N, Kb} = lists:foldl(
        fun(L, {In, N, Kb}) ->
            case re:run(L, "^([0-9a-f]+)-([0-9a-f]+) rw-p 00000000 00:00 0\\s*$", [{capture, all_but_first, list}]) of
                {match, [S, E]} ->
                    St = list_to_integer(S, 16), Sz = list_to_integer(E, 16) - St,
                    A = St rem 16#4000000 =:= 0 andalso Sz =< 16#4000000,
                    {A, N + case A of true -> 1; false -> 0 end, Kb};
                nomatch ->
                    case {In, re:run(L, "^Rss:\\s+(\\d+) kB", [{capture, all_but_first, list}])} of
                        {true, {match, [K]}} -> {false, N, Kb + list_to_integer(K)};
                        {_, {match, _}} -> {false, N, Kb};
                        _ -> {In, N, Kb}
                    end
            end
        end, {false, 0, 0}, binary:split(B, <<"\n">>, [global])),
    {N, Kb / 1024}.
