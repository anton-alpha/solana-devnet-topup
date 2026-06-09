#!/usr/bin/env bash
# buffer-deploy.sh — upgrade a Solana program from a funding wallet that
# is SEPARATE from a (possibly drained) upgrade authority.
#
# Why this exists
# ---------------
# A program upgrade needs a buffer account holding the whole new .so —
# for a ~700 KB program that is ~4.85 SOL of rent (mostly refunded after
# the swap). If your program's upgrade authority is also a busy fee-payer
# (a crank, a keeper) it may be drained to ~0 and unable to even hold that
# buffer momentarily. Funding it is futile — the daemon eats it.
#
# Two robust fixes, both supported here:
#   1. Move the upgrade authority to an idle wallet you control, fund THAT,
#      and deploy from it (recommended — see README).
#   2. Keep the authority where it is, fund the buffer from an idle wallet
#      via --buffer, and have the authority sign only the final swap (a
#      single cheap tx).
#
# This script implements (1): the funding wallet IS the upgrade authority.
# A persistent buffer keypair lets a flaky deploy RESUME on re-run instead
# of orphaning rent each attempt.
#
# Usage:
#   PROGRAM_ID=<id> SO=path/to/program.so AUTHORITY_KEYPAIR=~/idle.json \
#   MIN_SOL=6 ./buffer-deploy.sh
set -uo pipefail

: "${PROGRAM_ID:?set PROGRAM_ID}"
: "${SO:?set SO to the built .so path}"
: "${AUTHORITY_KEYPAIR:?set AUTHORITY_KEYPAIR (funding wallet = upgrade authority)}"
MIN_SOL="${MIN_SOL:-6}"
RPC="${RPC:-https://api.devnet.solana.com}"
BUFFER_KP="${BUFFER_KP:-$HOME/.solana-buffer-keypair.json}"
DONE="${DONE:-$HOME/.buffer-deploy.done}"
LOG="${LOG:-$HOME/.buffer-deploy.log}"

ts() { date -u +"%Y-%m-%dT%H:%M:%SZ"; }

[ -f "$DONE" ] && { echo "$(ts) already deployed (remove $DONE to redo)" >> "$LOG"; exit 0; }
[ -f "$SO" ]   || { echo "$(ts) .so not found: $SO" >> "$LOG"; exit 1; }

raw=$(solana balance "$AUTHORITY_KEYPAIR" --url "$RPC" 2>/dev/null | head -1)
[[ "$raw" =~ ^([0-9]+)(\.[0-9]+)?\ SOL$ ]] || { echo "$(ts) balance parse fail: $raw" >> "$LOG"; exit 1; }
if [ "${BASH_REMATCH[1]}" -lt "$MIN_SOL" ]; then
  echo "$(ts) waiting — authority has $raw (need ${MIN_SOL})" >> "$LOG"; exit 0
fi

echo "$(ts) funded ($raw) — deploying $PROGRAM_ID" >> "$LOG"
[ -f "$BUFFER_KP" ] || solana-keygen new --no-bip39-passphrase -s -o "$BUFFER_KP" >/dev/null 2>&1

if solana program deploy "$SO" \
     --program-id "$PROGRAM_ID" \
     --upgrade-authority "$AUTHORITY_KEYPAIR" \
     --keypair "$AUTHORITY_KEYPAIR" \
     --buffer "$BUFFER_KP" \
     --url "$RPC" >> "$LOG" 2>&1; then
  echo "$(ts) DEPLOY OK" >> "$LOG"; touch "$DONE"; exit 0
fi
echo "$(ts) deploy failed — re-run to resume from the same buffer" >> "$LOG"; exit 1
