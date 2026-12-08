# Writes N Erlang modules m_<i>.erl with 8 exported functions each, as bigrel.erl does.
[dir, n] = System.argv()
File.mkdir_p!(dir)

fun_src = fn i, f ->
  """
  f#{f}(#{"#"}{id := Id, name := Name} = M, Opts) when is_list(Opts) ->
    case maps:get(kind, M, default) of
      a -> {ok, Id, Name, <<"field_#{i}_#{f}">>, lists:keyfind(x, 1, Opts)};
      b -> {error, {invalid, Id, f#{f}_reason, [Name | Opts]}};
      c -> #{"#"}{id => Id, label => <<"Label #{i} #{f}">>, count => length(Opts) + #{f}};
      _ -> lists:map(fun({K, V}) -> {K, V, Id} end, Opts)
    end;
  f#{f}(Other, _Opts) -> {error, {bad_arg, Other, #{i}}}.
  """
end

for i <- 1..String.to_integer(n) do
  exports = Enum.map_join(1..8, ",", &"f#{&1}/2")
  body = Enum.map_join(1..8, "", &fun_src.(i, &1))
  File.write!(Path.join(dir, "m_#{i}.erl"), "-module(m_#{i}).\n-export([#{exports}]).\n" <> body)
end
