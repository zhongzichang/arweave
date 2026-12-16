-module(ar_device_lock_tests).

-test_category([fast]).

-include_lib("eunit/include/eunit.hrl").

%% @doc The store-to-device map may be built by joined nodes and by pool
%% clients, which mine without chain state; an unjoined non-pool node
%% keeps waiting for the join.
can_initialize_test_() ->
    [
        {"joined node",
         fun() ->
             ar_test_util:run_with_mocked(
                 [
                     {ar_node, is_joined, fun() -> true end},
                     {ar_pool, is_client, fun() -> false end}
                 ],
                 fun() -> ?assert(ar_device_lock:can_initialize()) end)
         end},
        {"joined pool client",
         fun() ->
             ar_test_util:run_with_mocked(
                 [
                     {ar_node, is_joined, fun() -> true end},
                     {ar_pool, is_client, fun() -> true end}
                 ],
                 fun() -> ?assert(ar_device_lock:can_initialize()) end)
         end},
        {"unjoined pool client",
         fun() ->
             ar_test_util:run_with_mocked(
                 [
                     {ar_node, is_joined, fun() -> false end},
                     {ar_pool, is_client, fun() -> true end}
                 ],
                 fun() -> ?assert(ar_device_lock:can_initialize()) end)
         end},
        {"unjoined non-pool node",
         fun() ->
             ar_test_util:run_with_mocked(
                 [
                     {ar_node, is_joined, fun() -> false end},
                     {ar_pool, is_client, fun() -> false end}
                 ],
                 fun() -> ?assertNot(ar_device_lock:can_initialize()) end)
         end}
    ].
