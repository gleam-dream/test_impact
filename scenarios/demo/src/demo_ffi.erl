-module(demo_ffi).
-export([triple/1, read_count/0, mode/0, put/1, get/0, spawn_work/1]).
triple(X) -> X * 3.
read_count() -> {ok, B} = file:read_file("priv/data.txt"), length(binary:split(B, <<"\n">>, [global, trim_all])).
mode() -> case os:getenv("DEMO_MODE") of false -> <<"unset">>; V -> list_to_binary(V) end.
put(V) -> persistent_term:put(demo_value, V), nil.
get() -> persistent_term:get(demo_value, <<"none">>).
spawn_work(X) ->
    Self = self(),
    spawn(fun() -> Self ! {done, worker:work(X)} end),
    receive {done, R} -> R after 1000 -> -1 end.
