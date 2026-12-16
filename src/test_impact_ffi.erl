-module(test_impact_ffi).
-export([arguments/0, project_name/0, build/0, write_report/2, halt/1]).

%% `gleam run -m test_impact` compiles only the modules test_impact reaches;
%% `gleam build` compiles the rest of src/ and test/.
build() ->
    case os:find_executable("gleam") of
        false -> {error, <<"gleam is not on PATH, so the tests cannot be built">>};
        Gleam ->
            Port = open_port({spawn_executable, Gleam},
                             [{args, ["build"]}, exit_status, stderr_to_stdout, binary]),
            build_output(Port, [])
    end.

build_output(Port, Acc) ->
    receive
        {Port, {data, D}} -> build_output(Port, [D | Acc]);
        {Port, {exit_status, 0}} -> {ok, nil};
        {Port, {exit_status, _}} ->
            {error, iolist_to_binary(["gleam build failed:\n" | lists:reverse(Acc)])}
    end.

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
