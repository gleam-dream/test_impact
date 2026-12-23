%% Discovers tests in the running VM and runs them in a child VM started with
%% the JIT function counters.
-module(test_impact_runner_ffi).
-export([ebins/0, discover/0, counters_supported/0, run_child/2]).

ebins() -> [list_to_binary(E) || E <- filelib:wildcard("build/dev/erlang/*/ebin")].

%% gleeunit's layout: every module under test/, each exported arity-0 function
%% ending in `_test`, and each EUnit generator ending in `_test_`.
discover() ->
    Files = filelib:wildcard("**/*.{erl,gleam}", "test"),
    Modules = lists:usort([module_of(F) || F <- Files]),
    [iolist_to_binary([atom_to_list(M), ":", atom_to_list(F)])
     || M <- Modules, code:ensure_loaded(M) =:= {module, M},
        {F, 0} <- M:module_info(exports), is_test(atom_to_list(F))].

module_of(F) ->
    case filename:extension(F) of
        ".erl" -> list_to_atom(filename:basename(F, ".erl"));
        ".gleam" -> list_to_atom(lists:flatten(string:replace(filename:rootname(F), "/", "@", all)))
    end.

is_test(Name) -> lists:suffix("_test", Name) orelse lists:suffix("_test_", Name).

%% code:coverage_support/0 arrived in OTP 27; an older VM runs every test.
counters_supported() ->
    erlang:system_info(emu_flavor) =:= jit
        andalso erlang:function_exported(code, coverage_support, 0)
        andalso code:coverage_support().

%% Starts the child, relays its output, and answers each test's map entry.
run_child(Project, Ids) ->
    Ebins = ebins(),
    Counters = counters_supported(),
    Dir = ".test_impact",
    ok = filelib:ensure_path(Dir),
    %% Names of this run alone, so two runs in one project never swap files.
    Run = integer_to_list(erlang:unique_integer([positive])) ++ "-" ++ os:getpid(),
    Request = filename:join(Dir, "request-" ++ Run),
    Response = filename:join(Dir, "response-" ++ Run),
    ok = file:write_file(Request, term_to_binary({Project, Ebins, Ids, Counters})),
    Erl = filename:join([code:root_dir(), "bin", "erl"]),
    Flags = case Counters of true -> ["+JPcover", "function_counters"]; false -> [] end,
    Args = Flags ++ ["-noshell"] ++ lists:append([["-pa", E] || E <- Ebins])
        ++ ["-eval", "test_impact_worker:main()", "-extra", Request, Response],
    Port = open_port({spawn_executable, Erl},
                     [{args, Args}, exit_status, use_stdio, stderr_to_stdout, binary, {line, 65536}]),
    Result = case relay(Port) of
        0 ->
            {ok, Bin} = file:read_file(Response),
            {ok, #{Id => {entry, Outcome, Entered} || {Id, Outcome, Entered} <- binary_to_term(Bin)}};
        Status ->
            {error, iolist_to_binary(io_lib:format("the test VM exited with status ~b", [Status]))}
    end,
    file:delete(Request),
    file:delete(Response),
    Result.

relay(Port) ->
    receive
        {Port, {data, {eol, Line}}} -> io:put_chars([Line, $\n]), relay(Port);
        {Port, {data, {noeol, Part}}} -> io:put_chars(Part), relay(Port);
        {Port, {exit_status, Status}} -> Status
    end.
