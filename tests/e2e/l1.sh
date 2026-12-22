#!/usr/bin/env bash
# transfers, delegation and smart contracts on a plain L1
. "$(dirname "$0")/lib.sh"

start "$IMAGE" "$PROTOCOL"

step "transfer"
client --wait 1 transfer 100 from alice to bob >/dev/null
wait_for 10 is "50100 ꜩ" client get balance for bob

step "batch of transfers"
client --wait 1 multiple transfers from alice using \
    '[{"destination":"bob","amount":"1"},{"destination":"baker1","amount":"1"}]' >/dev/null
wait_for 10 is "50101 ꜩ" client get balance for bob

step "delegation"
client --wait 1 set delegate for alice to baker1 >/dev/null
wait_for 10 is "$(client show address baker1 | sed -n 's/^Hash: //p') (known as baker1)" client get delegate for alice

step "contract"
client --wait 1 originate contract counter transferring 0 from alice \
    running 'parameter int; storage int; code { UNPAIR; ADD; NIL operation; PAIR }' --init 1 --burn-cap 1 >/dev/null
client --wait 1 transfer 0 from bob to counter --arg 41 --burn-cap 1 >/dev/null
wait_for 10 is 42 client get contract storage for counter

step "rpc on the flextesa port"
[ "$(level 20000)" -gt 0 ]

step "state is kept after a restart"
before=$(level)
docker restart "$C" >/dev/null
wait_ready
[ "$(level)" -gt "$before" ]
wait_for 10 is 42 client get contract storage for counter
step "done"
