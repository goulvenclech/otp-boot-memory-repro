-module(heur).
-export([mixed_pool/1, rechunk_bytes/1, mean_size/1]).

%% heur:mixed_pool([Out, N, SmallPool, BigPool, Every]): m_<i> comes from BigPool when
%% i rem Every == 0, from SmallPool otherwise.
mixed_pool([Out, NS, Small, Big, ES]) ->
    N = list_to_integer(NS), E = list_to_integer(ES),
    ok = filelib:ensure_dir(filename:join(Out, "x")),
    [begin
         F = "m_" ++ integer_to_list(I) ++ ".beam",
         Src = filename:join(case I rem E of 0 -> Big; _ -> Small end, F),
         {ok, _} = file:copy(Src, filename:join(Out, F))
     end || I <- lists:seq(1, N)],
    halt().

%% heur:rechunk_bytes([In, Out, MaxKB]): cuts every primLoad so that the .beam files of one
%% chunk add up to at most MaxKB (a chunk always takes at least one module).
rechunk_bytes([In, Out, KBS]) ->
    Max = list_to_integer(KBS) * 1024,
    {ok, Bin} = file:read_file(In),
    {script, Id, Cmds} = binary_to_term(Bin),
    {New, _} = lists:mapfoldl(
                 fun({path, Ps} = C, _) -> {[C], Ps};
                    ({primLoad, Ms}, Ps) -> {[{primLoad, C} || C <- by_bytes(Ms, Ps, Max)], Ps};
                    (C, Ps) -> {[C], Ps}
                 end, [], Cmds),
    Flat = lists:append(New),
    ok = file:write_file(Out, term_to_binary({script, Id, Flat})),
    io:format("~s: ~p primLoads~n", [Out, length([x || {primLoad, _} <- Flat])]),
    halt().

by_bytes(Ms, Ps, Max) ->
    {Chunks, Last, _} =
        lists:foldl(fun(M, {Acc, Cur, Size}) ->
                            S = size_of(M, Ps),
                            case Cur =/= [] andalso Size + S > Max of
                                true -> {[lists:reverse(Cur) | Acc], [M], S};
                                false -> {Acc, [M | Cur], Size + S}
                            end
                    end, {[], [], 0}, Ms),
    lists:reverse([lists:reverse(Last) | Chunks]).

size_of(M, Ps) ->
    F = atom_to_list(M) ++ ".beam",
    case [filelib:file_size(filename:join(P, F)) || P <- Ps, filelib:is_regular(filename:join(P, F))] of
        [S | _] -> S;
        [] -> 0
    end.

%% heur:mean_size([Dir]): prints the mean .beam size in Dir, in bytes.
mean_size([Dir]) ->
    Fs = filelib:wildcard(filename:join(Dir, "*.beam")),
    io:format("~s: ~p files, mean ~p bytes~n",
              [Dir, length(Fs), lists:sum([filelib:file_size(F) || F <- Fs]) div max(1, length(Fs))]),
    halt().
