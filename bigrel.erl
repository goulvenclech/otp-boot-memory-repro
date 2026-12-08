-module(bigrel).
-export([pool/1, release/1]).
%% Synthetic reproducer for the memory an embedded boot leaves behind. No real application code.
%% bigrel:pool([Dir, N, Funs]): writes N modules m_<i>.beam, each with Funs exported functions.
pool([Dir, NStr, FunsStr]) ->
    N = list_to_integer(NStr), F = list_to_integer(FunsStr),
    ok = filelib:ensure_dir(filename:join(Dir, "x")),
    lists:foreach(fun(I) -> write(Dir, I, F) end, lists:seq(1, N)),
    halt().
%% bigrel:release([Root, Pool, N]): a release with an app `big` of the first N pool modules,
%% built by systools:make_script, plus two edited copies of its boot script:
%%   big.boot      what systools writes: one primLoad per application
%%   big_c500.boot the same, every primLoad cut into chunks of at most 500 modules
release([Root, Pool, NStr]) ->
    N = list_to_integer(NStr),
    Lib = filename:join(Root, "lib"),
    BigEbin = filename:join([Lib, "big-1", "ebin"]),
    ProbeEbin = filename:join([Lib, "probe-1", "ebin"]),
    ok = filelib:ensure_dir(filename:join(BigEbin, "x")),
    ok = filelib:ensure_dir(filename:join(ProbeEbin, "x")),
    Mods = [list_to_atom("m_" ++ integer_to_list(I)) || I <- lists:seq(1, N)],
    [ok = hardlink(filename:join(Pool, atom_to_list(M) ++ ".beam"), filename:join(BigEbin, atom_to_list(M) ++ ".beam")) || M <- Mods],
    {ok, _} = file:copy(code:which(probe), filename:join(ProbeEbin, "probe.beam")),
    app(BigEbin, big, Mods), app(ProbeEbin, probe, [probe]),
    Vsn = fun(A) -> application:load(A), {ok, V} = application:get_key(A, vsn), V end,
    Rel = {release, {"big", "1"}, {erts, erlang:system_info(version)},
           [{kernel, Vsn(kernel)}, {stdlib, Vsn(stdlib)}, {probe, "1"}, {big, "1"}]},
    Base = filename:join(Root, "big"),
    ok = file:write_file(Base ++ ".rel", io_lib:format("~p.~n", [Rel])),
    {ok, _, _} = systools:make_script(Base, [{path, [filename:join([Lib, "*", "ebin"])]}, local, no_warn_sasl, silent]),
    {ok, [{script, Name, Cmds}]} = file:consult(Base ++ ".script"),
    Chunked = lists:flatmap(fun({primLoad, Ms}) -> [{primLoad, C} || C <- chunk(Ms, 500)]; (C) -> [C] end, Cmds),
    ok = file:write_file(Base ++ "_c500.boot", term_to_binary({script, Name, Chunked})),
    io:format("~s: ~p modules; primLoads: one-batch ~p, chunked ~p~n",
              [Base, N, length([x || {primLoad, _} <- Cmds]), length([x || {primLoad, _} <- Chunked])]),
    halt().
hardlink(From, To) ->
    case file:make_link(From, To) of
        ok -> ok;
        {error, eexist} -> ok;
        {error, exdev} -> {ok, _} = file:copy(From, To), ok
    end.
app(Ebin, Name, Mods) ->
    ok = file:write_file(filename:join(Ebin, atom_to_list(Name) ++ ".app"),
                         io_lib:format("~p.~n", [{application, Name, [{description, "synthetic"}, {vsn, "1"}, {modules, Mods}, {registered, []}, {applications, [kernel, stdlib]}]}])).
chunk([], _) -> [];
chunk(L, N) when length(L) =< N -> [L];
chunk(L, N) -> {H, T} = lists:split(N, L), [H | chunk(T, N)].
write(Dir, I, NF) ->
    Mod = list_to_atom("m_" ++ integer_to_list(I)),
    Exports = string:join([io_lib:format("f~p/2", [F]) || F <- lists:seq(1, NF)], ","),
    Src = lists:flatten([io_lib:format("-module(~p).~n-export([~s]).~n", [Mod, Exports]) | [fun_src(I, F) || F <- lists:seq(1, NF)]]),
    {ok, Toks, _} = erl_scan:string(Src),
    {ok, Mod, Bin} = compile:forms(forms(Toks, [], []), [binary]),
    ok = file:write_file(filename:join(Dir, atom_to_list(Mod) ++ ".beam"), Bin).
fun_src(I, F) ->
    io_lib:format(
      "f~p(#{id := Id, name := Name} = M, Opts) when is_list(Opts) ->~n"
      "  case maps:get(kind, M, default) of~n"
      "    a -> {ok, Id, Name, <<\"field_~p_~p\">>, lists:keyfind(x, 1, Opts)};~n"
      "    b -> {error, {invalid, Id, f~p_reason, [Name | Opts]}};~n"
      "    c -> #{id => Id, label => <<\"Label ~p ~p\">>, count => length(Opts) + ~p};~n"
      "    _ -> lists:map(fun({K, V}) -> {K, V, Id} end, Opts)~n"
      "  end;~n"
      "f~p(Other, _Opts) -> {error, {bad_arg, Other, ~p}}.~n",
      [F, I, F, F, I, F, F, F, I]).
forms([], [], Acc) -> lists:reverse(Acc);
forms([{dot, _} = D | T], Cur, Acc) -> {ok, Form} = erl_parse:parse_form(lists:reverse([D | Cur])), forms(T, [], [Form | Acc]);
forms([H | T], Cur, Acc) -> forms(T, [H | Cur], Acc).
