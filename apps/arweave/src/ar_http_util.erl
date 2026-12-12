-module(ar_http_util).
-test_category([fast]).

%% NOTE: tests in this module are currently disabled. They were
%% picked up by the CI test-discovery rewrite but never ran in CI
%% before, so their pass/fail behavior was unknown. Each `*_test/0'
%% or `*_test_/0' function has been renamed with a `_disabled'
%% suffix. To re-enable a test, remove the suffix and verify it
%% passes (and remove this header once all tests in the module
%% are re-enabled).


-export([get_tx_content_type/1, arweave_peer/1, client_ip/1]).

-include_lib("arweave/include/ar.hrl").
-include_lib("eunit/include/eunit.hrl").

-define(PRINTABLE_ASCII_REGEX, "^[ -~]*$").

%%%===================================================================
%%% Public interface.
%%%===================================================================

get_tx_content_type(#tx { tags = Tags }) ->
               case lists:keyfind(<<"Content-Type">>, 1, Tags) of
                   {<<"Content-Type">>, ContentType} ->
                       case is_valid_content_type(ContentType) of
                           true -> {valid, ContentType};
                           false -> invalid
                       end;
                   false ->
                       none
               end.

%%--------------------------------------------------------------------
%% @doc Check and valid `x-p2p-port' header.
%% @end
%%--------------------------------------------------------------------
-spec arweave_peer(Req) -> Return when
      Req :: cowboy:req(),
      Return :: {A, A, A, A, Port},
      A :: pos_integer(),
      Port :: pos_integer().

arweave_peer(Req) ->
    P2PPort = cowboy_req:header(<<"x-p2p-port">>, Req),
    {PeerIP, _PeerPort} = cowboy_req:peer(Req),
    {A, B, C, D} = client_ip(Req, PeerIP),
    {A, B, C, D, parse_peer_port(P2PPort)}.

%% @doc Parse the `x-p2p-port' header, falling back to the default
%% port when it is missing or invalid.
parse_peer_port(undefined) ->
    ?DEFAULT_HTTP_IFACE_PORT;
parse_peer_port(Binary) when is_binary(Binary) ->
    try ar_serialize:parse_integer(Binary) of
        P when P >= 1 andalso P =< 65535 ->
            P;
        _ ->
            ?DEFAULT_HTTP_IFACE_PORT
    catch
        _:_ ->
            ?DEFAULT_HTTP_IFACE_PORT
    end;
parse_peer_port(_) ->
    ?DEFAULT_HTTP_IFACE_PORT.

%% @doc Return the effective client IP of the request's connection.
client_ip(Req) ->
    {PeerIP, _PeerPort} = cowboy_req:peer(Req),
    client_ip(Req, PeerIP).

%% @doc Return the client address, honouring `x-forwarded-for' and the
%% PROXY protocol header when the connection comes through a proxy
%% listed in peers.proxy.
client_ip(Req, PeerIP) ->
    case is_trusted_proxy(PeerIP) of
        true -> client_ip_from_proxy(Req, PeerIP);
        false -> PeerIP
    end.

client_ip_from_proxy(Req, PeerIP) ->
    case forwarded_ip(Req) of
        undefined -> proxy_header_ip(Req, PeerIP);
        ForwardedIP -> ForwardedIP
    end.

forwarded_ip(Req) ->
    try cowboy_req:parse_header(<<"x-forwarded-for">>, Req) of
        [Forwarded | _] when is_binary(Forwarded) ->
            parse_ipv4(Forwarded);
        Forwarded when is_binary(Forwarded) ->
            parse_ipv4(Forwarded);
        _ ->
            undefined
    catch
        _:_ ->
            undefined
    end.

is_trusted_proxy(PeerIP) ->
    lists:member(PeerIP, proxy_peer_ips()).

proxy_peer_ips() ->
    [IP || Peer <- arweave_config:get([peers, proxy]),
        IP <- [peer_ip(Peer)]].

peer_ip({A, B, C, D, _Port}) ->
    {A, B, C, D};
peer_ip(_Peer) ->
    undefined.

proxy_header_ip(Req, PeerIP) ->
    case maps:get(proxy_header, Req, undefined) of
        #{ src_address := SourceIP } when is_binary(SourceIP) ->
            case parse_ipv4(SourceIP) of
                undefined -> PeerIP;
                IP -> IP
            end;
        #{ src_address := SourceIP } when is_tuple(SourceIP) ->
            SourceIP;
        _ ->
            PeerIP
    end.

parse_ipv4(Binary) when byte_size(Binary) =< 15 ->
    case inet:parse_ipv4strict_address(binary_to_list(Binary)) of
        {ok, IP} -> IP;
        _ -> undefined
    end;
parse_ipv4(_Binary) ->
    undefined.


%%%===================================================================
%%% Private functions.
%%%===================================================================

is_valid_content_type(ContentType) ->
    case re:run(
           ContentType,
           ?PRINTABLE_ASCII_REGEX,
           [dollar_endonly, {capture, none}]
          ) of
        match -> true;
        nomatch -> false
    end.

arweave_peer_test_disabled() ->
    [
                                                % an undefined x-p2p-port header should return the
                                                % default arweave port
     ?assertEqual(
        {1,2,3,4, ?DEFAULT_HTTP_IFACE_PORT},
        arweave_peer(#{
                       headers => #{},
                       peer => {{1,2,3,4}, 1234}
                      })
       ),

                                                % 1/TCP port is valid
     ?assertEqual(
        {1,2,3,4, 1},
        arweave_peer(#{
                       headers => #{ <<"x-p2p-port">> => <<"1">> },
                       peer => {{1,2,3,4}, 1234}
                      })
       ),

                                                % 65535/TCP port is valid
     ?assertEqual(
        {1,2,3,4, 65535},
        arweave_peer(#{
                       headers => #{ <<"x-p2p-port">> => <<"65535">> },
                       peer => {{1,2,3,4}, 1234}
                      })
       ),

                                                % 0/TCP port is invalid
     ?assertEqual(
        {1,2,3,4, ?DEFAULT_HTTP_IFACE_PORT},
        arweave_peer(#{
                       headers => #{ <<"x-p2p-port">> => <<"0">> },
                       peer => {{1,2,3,4}, 1234}
                      })
       ),

                                                % 65536/TCP port is invalid
     ?assertEqual(
        {1,2,3,4, ?DEFAULT_HTTP_IFACE_PORT},
        arweave_peer(#{
                       headers => #{ <<"x-p2p-port">> => <<"65536">> },
                       peer => {{1,2,3,4}, 1234}
                      })
       ),

                                                % a TCP port must be an integer, if not, a default
                                                % port is returned.
     ?assertEqual(
        {1,2,3,4, ?DEFAULT_HTTP_IFACE_PORT},
        arweave_peer(#{
                       headers => #{ <<"x-p2p-port">> => <<"test">> },
                       peer => {{1,2,3,4}, 1234}
                      })
       )
    ].
