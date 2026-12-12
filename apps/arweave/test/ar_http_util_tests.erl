-module(ar_http_util_tests).
-test_category([fast, vdf]).

-include_lib("eunit/include/eunit.hrl").
-include_lib("arweave/include/ar.hrl").

get_tx_content_type_test() ->
    ?assertEqual(
        none,
        content_type_from_tags([])
    ),
    ?assertEqual(
        {valid, <<"text/plain">>},
        content_type_from_tags([
            {<<"Content-Type">>, <<"text/plain">>}
        ])
    ),
    ?assertEqual(
        {valid, <<"text/html; charset=utf-8">>},
        content_type_from_tags([
            {<<"Content-Type">>, <<"text/html; charset=utf-8">>}
        ])
    ),
    ?assertEqual(
        {valid, <<"application/x.arweave-manifest+json">>},
        content_type_from_tags([
            {<<"Content-Type">>, <<"application/x.arweave-manifest+json">>}
        ])
    ),
    ?assertEqual(
        invalid,
        content_type_from_tags([
            {<<"Content-Type">>, <<"application/javascript\r\nSet-Cookie: foo=bar">>}
        ])
    ).

content_type_from_tags(Tags) ->
    ar_http_util:get_tx_content_type(#tx { tags = Tags }).

forwarded_for_from_untrusted_peer_is_ignored_test() ->
    with_peers_proxy([], fun() ->
        ?assertEqual(
            {198, 51, 100, 9, ?DEFAULT_HTTP_IFACE_PORT},
            ar_http_util:arweave_peer(
                forwarded_req(<<"203.0.113.7">>, {198, 51, 100, 9})))
    end).

forwarded_for_from_trusted_proxy_is_honoured_test() ->
    with_peers_proxy([{198, 51, 100, 9, 7000}], fun() ->
        ?assertEqual(
            {203, 0, 113, 7, ?DEFAULT_HTTP_IFACE_PORT},
            ar_http_util:arweave_peer(
                forwarded_req(<<"203.0.113.7">>, {198, 51, 100, 9})))
    end).

forwarded_for_chain_uses_the_first_address_test() ->
    with_peers_proxy([{198, 51, 100, 9, 7000}], fun() ->
        ?assertEqual(
            {203, 0, 113, 7, ?DEFAULT_HTTP_IFACE_PORT},
            ar_http_util:arweave_peer(
                forwarded_req(
                    <<"203.0.113.7, 198.51.100.20">>, {198, 51, 100, 9})))
    end).

invalid_forwarded_for_from_trusted_proxy_falls_back_test() ->
    with_peers_proxy([{198, 51, 100, 9, 7000}], fun() ->
        ?assertEqual(
            {198, 51, 100, 9, ?DEFAULT_HTTP_IFACE_PORT},
            ar_http_util:arweave_peer(
                forwarded_req(<<"not-an-ip">>, {198, 51, 100, 9})))
    end).

forwarded_req(ForwardedFor, PeerIP) ->
    #{headers => #{<<"x-forwarded-for">> => ForwardedFor},
      peer => {PeerIP, 1234}}.

with_peers_proxy(Peers, Fun) ->
    Original = arweave_config:get([peers, proxy]),
    ok = arweave_config:set([peers, proxy], Peers),
    try
        Fun()
    after
        ok = arweave_config:set([peers, proxy], Original)
    end.
