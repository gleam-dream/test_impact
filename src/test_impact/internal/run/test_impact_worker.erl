%% Runs inside the child VM the runner starts with the JIT function counters.
%% The tests run in one EUnit run with gleeunit's options, so they share one
%% test process as under `gleam test`, and a process one test links to
%% outlives it. Each test is wrapped in a local setup that resets the
%% counters before it and reads the functions it entered after it.
-module(test_impact_worker).
-export([main/0]).
-behaviour(eunit_listener).
-export([start/1, init/1, handle_begin/3, handle_end/3, handle_cancel/3, terminate/2]).

main() ->
    [Request, Response] = init:get_plain_arguments(),
    {ok, Bin} = file:read_file(Request),
    {Project, Ebins, Ids, Counters} = binary_to_term(Bin),
    %% The worker's own code runs around each test; it is not what the test
    %% reached.
    Modules = load(Ebins) -- [?MODULE],
    case application:ensure_all_started(binary_to_atom(Project)) of
        {ok, _} -> ok;
        {error, Why} ->
            io:format("test_impact: could not start the ~s application: ~0p~n", [Project, Why]),
            halt(2)
    end,
    Results = run(Ids, Modules, Counters, []),
    io:nl(),
    ok = file:write_file(Response, term_to_binary(Results, [{compressed, 1}])),
    halt(0).

%% Loads every module of the build, so each one counts from the first test.
load(Ebins) ->
    [M || E <- Ebins,
          B <- filelib:wildcard(binary_to_list(E) ++ "/*.beam"),
          M <- [list_to_atom(filename:basename(B, ".beam"))],
          code:ensure_loaded(M) =:= {module, M}].

%% Runs the tests in one EUnit run. A timeout kills the test process, as it
%% does under gleeunit, and EUnit then cancels the tests after it; those run
%% on in a new EUnit run.
run([], _Modules, _Counters, Acc) -> lists:reverse(Acc);
run(Ids, Modules, Counters, Acc) ->
    Indexed = lists:zip(lists:seq(1, length(Ids)), Ids),
    %% Test numbers restart in each EUnit run; Ref tells the runs apart.
    To = {self(), make_ref()},
    Spec = [wrap(K, Id, To, Modules, Counters) || {K, Id} <- Indexed],
    Options = [no_tty, {scale_timeouts, 10}, {report, {?MODULE, [To, maps:from_list(Indexed)]}}],
    Crash = try eunit:test(Spec, Options) of
        _ -> []
    catch Class:Reason ->
        [io_lib:format("  EUnit crashed: ~0tp:~0tP~n", [Class, Reason, 30])]
    end,
    Started = [{K, Id} || {K, Id} <- Indexed, started(To, K)],
    Ran = [result(To, K, Id, Modules, Counters, Crash) || {K, Id} <- Started],
    Rest = [Id || {K, Id} <- Indexed, not lists:keymember(K, 1, Started)],
    case {Ran, Rest} of
        %% Nothing ran: EUnit refused the whole run, so every test failed.
        {[], _} -> lists:reverse(Acc, [{Id, failed, []} || Id <- Rest]);
        _ -> run(Rest, Modules, Counters, lists:reverse(Ran, Acc))
    end.

wrap(K, Id, {Parent, Ref}, Modules, Counters) ->
    [M, F] = binary:split(Id, <<":">>),
    Setup = fun() ->
        Counters andalso lists:foreach(fun reset/1, Modules),
        Parent ! {test_impact_started, Ref, K}
    end,
    Cleanup = fun(_) ->
        Parent ! {test_impact_entered, Ref, K, entered(Modules, Counters)}
    end,
    {setup, local, Setup, Cleanup, spec(binary_to_atom(M), binary_to_atom(F))}.

spec(M, F) ->
    case lists:suffix("_test_", atom_to_list(F)) of
        true -> {generator, M, F};
        false -> {M, F}
    end.

started({_, Ref}, K) ->
    receive {test_impact_started, Ref, K} -> true after 0 -> false end.

%% A test the timeout killed never reached its cleanup; nothing ran after it,
%% so the counters still hold what it entered.
result({_, Ref}, K, Id, Modules, Counters, Crash) ->
    Entered = receive {test_impact_entered, Ref, K, E} -> E
              after 0 -> entered(Modules, Counters)
              end,
    %% The listener printed every outcome it answered; a test it never
    %% answered for is failed here, with the crash that cut the run short.
    Outcome = receive {test_impact_outcome, Ref, K, O} -> O
              after 0 ->
                  io:format("~nFAIL ~ts~n~ts", [Id, no_outcome(Crash)]),
                  failed
              end,
    {Id, Outcome, Entered}.

no_outcome([]) -> "  EUnit reported no outcome\n";
no_outcome(Crash) -> Crash.

reset(M) -> try code:reset_coverage(M) catch _:_ -> ok end.

entered(_Modules, false) -> [];
entered(Modules, true) ->
    %% Every counter is read before the first key is made, so the key
    %% function's own calls are not counted as what the test entered.
    Read = [{M, Fs} || M <- Modules, Fs <- [entered(M)], Fs =/= []],
    lists:append([[test_impact_fingerprint_ffi:key(M, '$module', 0)
                   | [test_impact_fingerprint_ffi:key(M, F, A) || {F, A} <- Fs]]
                  || {M, Fs} <- Read]).

entered(M) ->
    try code:get_coverage(function, M) of
        Counts -> [FA || {FA, N} <- Counts, N > 0]
    catch _:_ -> []
    end.

%% An EUnit listener. Test K is the K-th top-level group: it gathers what
%% failed inside it and, when the group ends or is cancelled after it began,
%% prints its result and answers its outcome to the worker. A group cancelled
%% before it began never ran. A cancelled group's result waits for the next
%% event, because EUnit gives the reason a generator failed only after it,
%% on the cancel of the whole run.
start(Options) -> eunit_listener:start(?MODULE, Options).

-record(st, {to, ids, began = #{}, failures = #{}, held = none}).

init([To, Ids]) -> #st{to = To, ids = Ids}.

handle_begin(group, Data, St0) ->
    St = release(St0),
    case proplists:get_value(id, Data) of
        [K] -> St#st{began = (St#st.began)#{K => true}};
        _ -> St
    end;
handle_begin(_, _, St) -> release(St).

handle_end(test, Data, St0) ->
    St = release(St0),
    case proplists:get_value(status, Data) of
        ok -> St;
        Status -> fail(top(Data), failure(Data, Status), St)
    end;
handle_end(group, Data, St0) ->
    St = release(St0),
    case proplists:get_value(id, Data) of
        [K] -> finish(K, St);
        _ -> St
    end;
handle_end(_, _, St) -> release(St).

handle_cancel(_, Data, St = #st{held = Held}) ->
    case {proplists:get_value(id, Data), proplists:get_value(reason, Data)} of
        {[], {abort, Why}} when Held =/= none ->
            release(fail(Held, io_lib:format("  ~0tP~n", [Why, 40]), St));
        {[], _} -> release(St);
        {Id, Why} ->
            St1 = release(St),
            K = hd(Id),
            case maps:is_key(K, St1#st.began) of
                false -> St1;
                true ->
                    St2 = case Why of
                        undefined -> St1;
                        _ -> fail(K, io_lib:format("  cancelled: ~0tP~n", [Why, 40]), St1)
                    end,
                    case Id of
                        [K] -> St2#st{held = K};
                        _ -> St2
                    end
            end
    end.

terminate(_, St) -> release(St).

release(St = #st{held = none}) -> St;
release(St = #st{held = K, failures = Fs}) ->
    St1 = case maps:is_key(K, Fs) of
        true -> St;
        false -> fail(K, "  cancelled\n", St)
    end,
    finish(K, St1#st{held = none}).

top(Data) ->
    case proplists:get_value(id, Data) of
        [K | _] -> K;
        _ -> 0
    end.

fail(K, Text, St = #st{failures = Fs}) ->
    St#st{failures = Fs#{K => [Text | maps:get(K, Fs, [])]}}.

finish(K, St = #st{to = {Parent, Ref}, ids = Ids, failures = Fs}) ->
    case maps:find(K, Fs) of
        error ->
            io:put_chars("."),
            Parent ! {test_impact_outcome, Ref, K, passed};
        {ok, Texts} ->
            io:format("~nFAIL ~ts~n~ts", [maps:get(K, Ids), lists:reverse(Texts)]),
            Parent ! {test_impact_outcome, Ref, K, failed}
    end,
    St#st{failures = maps:remove(K, Fs), began = maps:remove(K, St#st.began)}.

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
