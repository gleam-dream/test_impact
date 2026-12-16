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

%% A report path that no process can write, root included: a link into a
%% directory that does not exist. Removing the link still works.
unwritable_report(Name) ->
    Path = filename:join(["build", "test_impact_fixtures", binary_to_list(Name), "report.json"]),
    ok = filelib:ensure_dir(Path),
    _ = file:delete(Path),
    ok = file:make_symlink("missing/report.json", Path),
    list_to_binary(Path).

%% True for a file or a link, dangling or not.
exists(Path) -> element(1, file:read_link_info(Path)) =:= ok.
