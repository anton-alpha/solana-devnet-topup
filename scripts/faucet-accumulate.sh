#!/usr/bin/env bash
# faucet-accumulate.sh — patiently accumulate devnet SOL into ONE wallet.
#
# The point of this script is not cleverness — the public devnet faucet
# is rate-limited and there is no way around that. The point is to run
# from a residential IP (cron / launchd), top up a SINGLE wallet that
# NOTHING ELSE SPENDS FROM, and let small drips add up over many windows.
#
# The common mistake (see README "The drain trap") is airdropping into a
# wallet that some daemon also uses as a fee-payer — the SOL is spent as
# fast as it arrives and never accumulates. Point this at an otherwise
# idle wallet and it will climb.
#
# Usage:
#   TARGET_PUBKEY=<base58> TARGET_SOL=6 ./faucet-accumulate.sh
#
# Idempotent + cron-safe: exits 0 once the wallet is at/above target.
set -uo pipefail

: "${TARGET_PUBKEY:?set TARGET_PUBKEY to the wallet to accumulate into}"
TARGET_SOL="${TARGET_SOL:-5}"
AMOUNT="${AMOUNT:-2}"                    # public faucet single-call cap
RPC="${RPC:-https://api.devnet.solana.com}"
LOG="${LOG:-$HOME/.faucet-accumulate.log}"

ts() { date -u +"%Y-%m-%dT%H:%M:%SZ"; }

balance_whole() {
  local raw; raw=$(solana balance "$TARGET_PUBKEY" --url "$RPC" 2>/dev/null | head -1)
  [[ "$raw" =~ ^([0-9]+)(\.[0-9]+)?\ SOL$ ]] && echo "${BASH_REMATCH[1]}" || echo ""
}

cur=$(balance_whole)
if [ -n "$cur" ] && [ "$cur" -ge "$TARGET_SOL" ]; then
  echo "$(ts) at-target (${cur}+ SOL >= $TARGET_SOL) — no-op" >> "$LOG"
  exit 0
fi

echo "$(ts) attempt: ${cur:-?} SOL -> target $TARGET_SOL (request $AMOUNT)" >> "$LOG"
if out=$(solana airdrop "$AMOUNT" "$TARGET_PUBKEY" --url "$RPC" 2>&1) \
   && echo "$out" | grep -q "Signature:"; then
  sig=$(echo "$out" | grep -oE "Signature: [A-Za-z0-9]+" | awk '{print $2}')
  echo "$(ts) landed $AMOUNT SOL sig=$sig" >> "$LOG"
  exit 0
fi
echo "$(ts) declined (rate-limited or faucet degraded): $(echo "$out" | tail -1)" >> "$LOG"
exit 1
