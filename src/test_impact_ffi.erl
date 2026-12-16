-module(test_impact_ffi).
-export([arguments/0, project_name/0, write_report/2, halt/1]).

arguments() -> [unicode:characters_to_binary(A) || A <- init:get_plain_arguments()].

project_name() ->
    {ok, Toml} = file:read_file("gleam.toml"),
    case re:run(Toml, "^name\\s*=\\s*\"([^\"]+)\"", [multiline, {capture, [1], binary}]) of
        {match, [Name]} -> {ok, Name};
        nomatch -> {error, nil}
    end.

%% Report: {Full :: bool, Reason :: binary, Ran :: [{Id, Reason, Outcome}], Skipped :: [Id]}
write_report(Path, {Full, Reason, Ran, Skipped}) ->
    Doc = #{<<"full_run">> => Full,
            <<"full_run_reason">> => Reason,
            <<"ran">> => [#{<<"test">> => I, <<"reason">> => R, <<"outcome">> => O} || {I, R, O} <- Ran],
            <<"skipped">> => Skipped},
    _ = filelib:ensure_dir(Path),
    _ = file:write_file(Path, json:encode(Doc)),
    nil.

halt(Code) -> erlang:halt(Code).
