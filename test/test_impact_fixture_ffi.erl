%% Test fixture: compiles Erlang source into a fresh directory.
-module(test_impact_fixture_ffi).
-export([compile/2, unwritable_report/1, exists/1]).

compile(Name, Source) ->
    Dir = filename:join(["build", "test_impact_fixtures", binary_to_list(Name)]),
    ok = filelib:ensure_path(Dir),
    [file:delete(F) || F <- filelib:wildcard(Dir ++ "/*")],
    Src = filename:join(Dir, "fixture.erl"),
    ok = file:write_file(Src, Source),
    {ok, _} = compile:file(Src, [{outdir, Dir}, return_errors]),
    list_to_binary(Dir).

%% An earlier run's report that cannot be overwritten, in a directory that
%% still allows removing it.
unwritable_report(Name) ->
    Path = filename:join(["build", "test_impact_fixtures", binary_to_list(Name), "report.json"]),
    ok = filelib:ensure_dir(Path),
    _ = file:change_mode(Path, 8#644),
    ok = file:write_file(Path, <<"{\"earlier\":true}">>),
    ok = file:change_mode(Path, 8#444),
    list_to_binary(Path).

exists(Path) -> filelib:is_regular(Path).
