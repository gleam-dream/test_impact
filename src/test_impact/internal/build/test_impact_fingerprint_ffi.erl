%% Fingerprints of compiled functions, read with beam_disasm.
-module(test_impact_fingerprint_ffi).
-export([fingerprints/1, key/3, environment/1]).

%% Every function of every module in the given ebin directories, keyed
%% `module:function/arity`, plus `module:$module/0` for the module's attributes.
fingerprints(Ebins) ->
    Beams = [B || E <- Ebins, B <- filelib:wildcard(binary_to_list(E) ++ "/*.beam")],
    lists:foldl(fun module/2, #{}, Beams).

module(Beam, Acc) ->
    case beam_disasm:file(Beam) of
        {beam_file, M, _Exports, Attrs, _Info, Functions} ->
            Acc1 = Acc#{key(M, '$module', 0) => hash([A || A = {K, _} <- Attrs, K =/= vsn])},
            lists:foldl(
                fun({function, F, Arity, _Entry, Code}, A) ->
                    A#{key(M, F, Arity) => hash(normalize(Code))}
                end, Acc1, Functions);
        _ -> Acc
    end.

key(M, F, A) -> iolist_to_binary(io_lib:format("~s:~s/~b", [M, F, A])).

hash(Term) -> binary:encode_hex(erlang:md5(term_to_binary(Term, [deterministic]))).

%% Source positions and module-wide numbering are dropped, so an edit elsewhere
%% in the module leaves this function's fingerprint alone.
normalize(Code) ->
    Labels = [L || {label, L} <- Code],
    Local = maps:from_list(lists:zip(Labels, lists:seq(1, length(Labels)))),
    [relabel(I, Local) || I <- Code, not position(I)].

position({line, _}) -> true;
position({executable_line, _, _}) -> true;
position(_) -> false.

%% A fun's index and checksum count the module's lambdas, so a lambda added
%% elsewhere changes them without changing what this function does.
relabel({make_fun3, F, _Index, _Uniq, Dst, Env}, L) -> relabel({make_fun3, F, Dst, Env}, L);
relabel({make_fun2, F, _Index, _Uniq, Free}, L) -> relabel({make_fun2, F, Free}, L);
%% Gleam's assert and panic errors carry their source position.
relabel({literal, Lit}, _) -> {literal, unplace(Lit)};
relabel({label, N}, L) -> {label, maps:get(N, L, {ext, N})};
relabel({f, N}, L) when is_integer(N), N > 0 -> {f, maps:get(N, L, {ext, N})};
relabel(T, L) when is_tuple(T) -> list_to_tuple(relabel(tuple_to_list(T), L));
relabel([H | T], L) -> [relabel(H, L) | relabel(T, L)];
relabel(X, _) -> X.

%% Only the errors the Gleam compiler builds, which always name their module,
%% function, file and line; any other map is left whole.
unplace(#{gleam_error := _, module := _, function := _, file := _, line := _} = E) ->
    maps:without([line, start, 'end', value_start, value_end, pattern_start,
                  pattern_end, expression_start, expression_end], E);
unplace(X) -> X.

%% The runtime a map is valid in: the OTP and ERTS releases, and each
%% application's start configuration, without its version and module list.
environment(Ebins) ->
    Apps = [{list_to_binary(filename:basename(F, ".app")), hash(app_config(F))}
            || E <- Ebins, F <- filelib:wildcard(binary_to_list(E) ++ "/*.app")],
    {environment,
     list_to_binary(erlang:system_info(otp_release)),
     list_to_binary(erlang:system_info(version)),
     maps:from_list(Apps)}.

app_config(F) ->
    case file:consult(F) of
        {ok, [{application, _, Props}]} ->
            lists:sort([P || P = {K, _} <- Props,
                             lists:member(K, [env, mod, applications, included_applications, start_phases])]);
        _ -> unreadable
    end.
