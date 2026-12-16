%% File access for the test map: compressed external term format, written
%% through a temporary file and a rename so a failed write keeps the old map.
-module(test_impact_store_ffi).
-export([read/1, write/2]).

read(Path) ->
    case file:read_file(Path) of
        {ok, Bin} ->
            try {ok, binary_to_term(Bin, [safe])}
            catch _:_ -> {error, nil}
            end;
        {error, _} -> {error, nil}
    end.

write(Path, Term) ->
    %% A temporary name of this write alone, so concurrent writes never publish
    %% each other's unfinished file.
    Unique = integer_to_binary(erlang:unique_integer([positive])),
    Pid = list_to_binary(os:getpid()),
    Tmp = <<Path/binary, ".", Pid/binary, "-", Unique/binary, ".tmp">>,
    case filelib:ensure_dir(Path) of
        ok ->
            case file:write_file(Tmp, term_to_binary(Term, [{compressed, 6}])) of
                ok ->
                    case file:rename(Tmp, Path) of
                        ok -> {ok, nil};
                        {error, R} -> {error, reason(R)}
                    end;
                {error, R} -> {error, reason(R)}
            end;
        {error, R} -> {error, reason(R)}
    end.

reason(R) -> unicode:characters_to_binary(file:format_error(R)).
