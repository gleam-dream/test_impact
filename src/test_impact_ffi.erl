-module(test_impact_ffi).
-export([arguments/0, project_name/0, build/0, stop_application/1, write_report/2, halt/1]).

%% `gleam run` starts the project's application before `main`; the test VM
%% starts its own, so the parent's must not hold ports or locks meanwhile.
%% The parent runs none of the project's code afterwards, so its info reports,
%% such as this stop's, are only noise.
stop_application(Project) ->
    _ = logger:update_primary_config(#{level => warning}),
    _ = application:stop(binary_to_atom(Project)),
    nil.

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
    %% The top-level `name` key, bare or quoted, with either kind of string.
    case re:run(Toml, "^\\s*[\"']?name[\"']?\\s*=\\s*[\"']([^\"']+)[\"']", [multiline, {capture, [1], binary}]) of
        {match, [Name]} -> {ok, Name};
        nomatch -> {error, nil}
    end.

%% Report: {Full :: bool, Reason :: binary, Ran :: [{Id, Reason, Outcome}], Skipped :: [Id]}
write_report(Path, {Full, Reason, Ran, Skipped, Elsewhere}) ->
    Doc = #{<<"full_run">> => Full,
            <<"full_run_reason">> => Reason,
            <<"ran">> => [#{<<"test">> => I, <<"reason">> => R, <<"outcome">> => O} || {I, R, O} <- Ran],
            <<"skipped">> => Skipped,
            <<"other_shards">> => Elsewhere},
    %% The json module arrived in OTP 27; an older VM runs every test and
    %% says that the report was not saved.
    JsonAvailable = code:ensure_loaded(json) =:= {module, json},
    Written = case JsonAvailable andalso filelib:ensure_dir(Path) of
        false -> {error, <<"writing it needs OTP 27 or later">>};
        ok ->
            case file:write_file(Path, json:encode(Doc)) of
                ok -> {ok, nil};
                {error, R} -> {error, unicode:characters_to_binary(file:format_error(R))}
            end;
        {error, R} -> {error, unicode:characters_to_binary(file:format_error(R))}
    end,
    %% A report from an earlier run must not pass for this one's.
    case Written of
        {ok, nil} -> ok;
        {error, _} -> _ = file:delete(Path), ok
    end,
    Written.

halt(Code) -> erlang:halt(Code).
