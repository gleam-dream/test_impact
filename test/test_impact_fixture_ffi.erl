%% Test fixture: compiles Erlang source into a fresh directory.
-module(test_impact_fixture_ffi).
-export([compile/2]).

compile(Name, Source) ->
    Dir = filename:join(["build", "test_impact_fixtures", binary_to_list(Name)]),
    ok = filelib:ensure_path(Dir),
    [file:delete(F) || F <- filelib:wildcard(Dir ++ "/*")],
    Src = filename:join(Dir, "fixture.erl"),
    ok = file:write_file(Src, Source),
    {ok, _} = compile:file(Src, [{outdir, Dir}, return_errors]),
    list_to_binary(Dir).
