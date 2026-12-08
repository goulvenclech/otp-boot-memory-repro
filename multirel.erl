-module(multirel).
-export([release/1, rechunk/1]).
%% multirel:release([Root, Pool, Apps, PerApp]): a release of Apps applications a1..aK with PerApp
%% pool modules each, built by systools:make_script, plus an edited copy of its boot script:
%%   multi.boot        what systools writes: one primLoad per application
%%   multi_merged.boot every primLoad after {kernel_load_completed} merged into one, which is
%%                     what loading all applications in one batch at boot amounts to
release([Root, Pool, AppsStr, PerStr]) ->
    Apps = list_to_integer(AppsStr), Per = list_to_integer(PerStr),
    Lib = filename:join(Root, "lib"),
    Names = [list_to_atom("a" ++ integer_to_list(A)) || A <- lists:seq(1, Apps)],
    lists:foreach(
      fun({A, Name}) ->
              Ebin = filename:join([Lib, atom_to_list(Name) ++ "-1", "ebin"]),
              ok = filelib:ensure_dir(filename:join(Ebin, "x")),
              Mods = [list_to_atom("m_" ++ integer_to_list(I)) || I <- lists:seq((A - 1) * Per + 1, A * Per)],
              [ok = copy(filename:join(Pool, atom_to_list(M) ++ ".beam"), filename:join(Ebin, atom_to_list(M) ++ ".beam")) || M <- Mods],
              app(Ebin, Name, Mods)
      end, lists:zip(lists:seq(1, Apps), Names)),
    ProbeEbin = filename:join([Lib, "probe-1", "ebin"]),
    ok = filelib:ensure_dir(filename:join(ProbeEbin, "x")),
    {ok, _} = file:copy(code:which(probe), filename:join(ProbeEbin, "probe.beam")),
    app(ProbeEbin, probe, [probe]),
    Vsn = fun(A) -> application:load(A), {ok, V} = application:get_key(A, vsn), V end,
    Rel = {release, {"multi", "1"}, {erts, erlang:system_info(version)},
           [{kernel, Vsn(kernel)}, {stdlib, Vsn(stdlib)}, {probe, "1"} | [{N, "1"} || N <- Names]]},
    Base = filename:join(Root, "multi"),
    ok = file:write_file(Base ++ ".rel", io_lib:format("~p.~n", [Rel])),
    {ok, _, _} = systools:make_script(Base, [{path, [filename:join([Lib, "*", "ebin"])]}, local, no_warn_sasl, silent]),
    {ok, [{script, Name, Cmds}]} = file:consult(Base ++ ".script"),
    {Head, [K | Tail]} = lists:splitwith(fun(C) -> C =/= {kernel_load_completed} end, Cmds),
    {Loads, Rest} = lists:splitwith(fun({progress, modules_loaded}) -> false; (_) -> true end, Tail),
    All = lists:append([Ms || {primLoad, Ms} <- Loads]),
    %% init applies one {path, Dirs} at a time, so the merged load gets every directory in one path.
    Dirs = lists:append([Ds || {path, Ds} <- Loads]),
    Merged = Head ++ [K, {path, Dirs}, {primLoad, All}] ++ Rest,
    ok = file:write_file(Base ++ "_merged.boot", term_to_binary({script, Name, Merged})),
    io:format("~s: ~p apps x ~p modules; primLoads after kernel_load_completed: ~p, merged 1 of ~p modules~n",
              [Base, Apps, Per, length([x || {primLoad, _} <- Loads]), length(All)]),
    halt().
%% multirel:rechunk([In, Out, Size]): copy of boot file In with every primLoad cut into chunks of Size.
rechunk([In, Out, SizeStr]) ->
    Size = list_to_integer(SizeStr),
    {ok, Bin} = file:read_file(In),
    {script, Name, Cmds} = binary_to_term(Bin),
    New = lists:flatmap(fun({primLoad, Ms}) -> [{primLoad, C} || C <- chunk(Ms, Size)]; (C) -> [C] end, Cmds),
    ok = file:write_file(Out, term_to_binary({script, Name, New})),
    halt().
chunk([], _) -> [];
chunk(L, N) when length(L) =< N -> [L];
chunk(L, N) -> {H, T} = lists:split(N, L), [H | chunk(T, N)].
copy(From, To) ->
    case file:make_link(From, To) of
        ok -> ok;
        {error, eexist} -> ok;
        {error, exdev} -> {ok, _} = file:copy(From, To), ok
    end.
app(Ebin, Name, Mods) ->
    ok = file:write_file(filename:join(Ebin, atom_to_list(Name) ++ ".app"),
                         io_lib:format("~p.~n", [{application, Name, [{description, "synthetic"}, {vsn, "1"}, {modules, Mods}, {registered, []}, {applications, [kernel, stdlib]}]}])).
