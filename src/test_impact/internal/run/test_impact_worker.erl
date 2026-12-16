%% Runs inside the child VM the runner starts with the JIT function counters.
%% Each test runs alone through EUnit, with gleeunit's options, and the
%% functions it entered are read from the counters afterwards.
-module(test_impact_worker).
-export([main/0]).
-behaviour(eunit_listener).
-export([start/1, init/1, handle_begin/3, handle_end/3, handle_cancel/3, terminate/2]).

main() ->
    [Request, Response] = init:get_plain_arguments(),
    {ok, Bin} = file:read_file(Request),
    {Project, Ebins, Ids, Counters} = binary_to_term(Bin),
    Modules = load(Ebins),
    case application:ensure_all_started(binary_to_atom(Project)) of
        {ok, _} -> ok;
        {error, Why} ->
            io:format("test_impact: could not start the ~s application: ~0p~n", [Project, Why]),
            halt(2)
    end,
    Results = [run(Id, Modules, Counters) || Id <- Ids],
    io:nl(),
    ok = file:write_file(Response, term_to_binary(Results, [{compressed, 1}])),
    halt(0).

%% Loads every module of the build, so each one counts from the first test.
load(Ebins) ->
    [M || E <- Ebins,
          B <- filelib:wildcard(binary_to_list(E) ++ "/*.beam"),
          M <- [list_to_atom(filename:basename(B, ".beam"))],
          code:ensure_loaded(M) =:= {module, M}].

run(Id, Modules, Counters) ->
    Counters andalso lists:foreach(fun reset/1, Modules),
    [M, F] = binary:split(Id, <<":">>),
    Spec = spec(binary_to_atom(M), binary_to_atom(F)),
    Options = [no_tty, {scale_timeouts, 10}, {report, {?MODULE, [self()]}}],
    Outcome = try eunit:test(Spec, Options) of
        ok -> passed;
        _ -> failed
    catch Class:Reason ->
        self() ! {test_impact_failure, io_lib:format("  EUnit crashed: ~0tp:~0tP~n", [Class, Reason, 30])},
        failed
    end,
    Entered = case Counters of
        true -> lists:append([entered(Mod) || Mod <- Modules]);
        false -> []
    end,
    Failures = collect_failures([]),
    case Outcome of
        passed -> io:put_chars(".");
        failed -> io:format("~nFAIL ~s~n~s", [Id, Failures])
    end,
    {Id, Outcome, Entered}.

spec(M, F) ->
    case lists:suffix("_test_", atom_to_list(F)) of
        true -> {generator, M, F};
        false -> {M, F}
    end.

reset(M) -> try code:reset_coverage(M) catch _:_ -> ok end.

entered(M) ->
    try code:get_coverage(function, M) of
        Counts ->
            case [test_impact_fingerprint_ffi:key(M, F, A) || {{F, A}, N} <- Counts, N > 0] of
                [] -> [];
                Keys -> [test_impact_fingerprint_ffi:key(M, '$module', 0) | Keys]
            end
    catch _:_ -> []
    end.

collect_failures(Acc) ->
    receive {test_impact_failure, Text} -> collect_failures([Text | Acc])
    after 0 -> lists:reverse(Acc)
    end.

%% A minimal EUnit listener: it forwards what failed, and the test's output, to
%% the worker.
start(Options) -> eunit_listener:start(?MODULE, Options).

init([Parent]) -> Parent.

handle_begin(_, _, Parent) -> Parent.

handle_end(test, Data, Parent) ->
    case proplists:get_value(status, Data) of
        ok -> ok;
        Status -> Parent ! {test_impact_failure, failure(Data, Status)}
    end,
    Parent;
handle_end(_, _, Parent) -> Parent.

handle_cancel(_, Data, Parent) ->
    Parent ! {test_impact_failure, io_lib:format("  cancelled: ~0tp~n", [proplists:get_value(reason, Data)])},
    Parent.

terminate(_, Parent) -> Parent.

failure(Data, Status) ->
    Out = proplists:get_value(output, Data, []),
    Output = case iolist_size(Out) of
        0 -> [];
        _ -> ["  output:\n", Out, "\n"]
    end,
    [describe(Status) | Output].

%% Gleam's assert, panic, todo and let assert errors carry the file, line,
%% message and values; anything else is printed as the Erlang term.
describe({error, {_Class, #{gleam_error := _, file := File, line := Line, message := Message} = E, _Stack}}) ->
    Values = case E of
        #{left := #{value := L}, right := #{value := R}} ->
            [io_lib:format("    left:  ~ts~n    right: ~ts~n", [inspect(L), inspect(R)])];
        #{value := V} -> [io_lib:format("    value: ~ts~n", [inspect(V)])];
        _ -> []
    end,
    [io_lib:format("  ~ts:~b ~ts~n", [File, Line, Message]) | Values];
describe({error, {Class, Reason, Stack}}) ->
    io_lib:format("  ~p: ~0tP~n    ~0tP~n", [Class, Reason, 30, Stack, 20]);
describe(Status) ->
    io_lib:format("  ~0tP~n", [Status, 40]).

%% Gleam syntax when the standard library is loaded, Erlang syntax otherwise.
inspect(V) ->
    try 'gleam@string':inspect(V)
    catch _:_ -> io_lib:format("~0tP", [V, 30])
    end.
