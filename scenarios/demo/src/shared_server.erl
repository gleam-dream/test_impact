%% A server the tests share, started once per VM by the first test that
%% asks for it and linked to that test's process, as a test harness starts
%% one with start_link. It traps exits, as every OTP supervisor does, so it
%% stops when the process it is linked to ends.
-module(shared_server).
-behaviour(gen_server).
-export([ping/0, init/1, handle_call/3, handle_cast/2, handle_info/2]).

ping() ->
    case persistent_term:get(shared_server_started, false) of
        true -> ok;
        false ->
            {ok, _} = gen_server:start_link({local, shared_server}, ?MODULE, [], []),
            persistent_term:put(shared_server_started, true)
    end,
    try gen_server:call(shared_server, ping, 1000)
    catch exit:_ -> <<"gone">>
    end.

init([]) ->
    process_flag(trap_exit, true),
    {ok, 0}.

handle_call(ping, _From, N) -> {reply, <<"pong">>, N + 1}.
handle_cast(_, N) -> {noreply, N}.
handle_info(_, N) -> {noreply, N}.
