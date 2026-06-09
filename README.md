# solana-devnet-topup

Two small, dependency-free scripts for a problem that wastes a lot of
Solana devnet time: **you can't get enough devnet SOL to upgrade a
program, and you're not sure why.**

The usual answer ("the faucet is rate-limited") is almost never the real
reason. This repo documents the real ones and gives you a setup that
actually accumulates.

## The drain trap (the real reason airdrops "never work")

If you airdrop devnet SOL into a wallet that a daemon also uses as its
fee-payer — an oracle crank, a keeper, a bot — the SOL is spent as fast
as it arrives. You airdrop 2 SOL, check back in ten minutes, and it's at
zero again. It looks like the faucet failed; really your own daemon ate
it. Funding that wallet is futile by construction.

A program's **upgrade authority** is a common victim: people reuse the
deploy keypair as a crank fee-payer, then can't upgrade because the
authority can never hold the ~4.85 SOL a buffer needs.

**Fix:** accumulate into a wallet that *nothing else spends from*, and
deploy from there.

## Two scripts

### `scripts/faucet-accumulate.sh`
Patiently tops up one idle wallet from the public faucet. Run it from
cron or launchd on a **residential IP** (cloud/CI IP ranges are widely
blocklisted by the faucet). Small windowed drips add up because nothing
spends them.

```bash
TARGET_PUBKEY=<your_idle_wallet> TARGET_SOL=6 ./scripts/faucet-accumulate.sh
```

### `scripts/buffer-deploy.sh`
Upgrades a program from a funding wallet that is separate from a drained
authority. Either move the upgrade authority to your idle wallet first
(recommended):

```bash
solana program set-upgrade-authority <PROGRAM_ID> \
  --new-upgrade-authority <IDLE_PUBKEY> \
  --upgrade-authority <OLD_KEYPAIR> \
  --skip-new-upgrade-authority-signer-check --url devnet
```

…then fund the idle wallet and deploy from it:

```bash
PROGRAM_ID=<id> SO=target/deploy/program.so \
AUTHORITY_KEYPAIR=~/idle.json MIN_SOL=6 ./scripts/buffer-deploy.sh
```

A persistent buffer keypair means a flaky deploy **resumes** on re-run
instead of orphaning the buffer rent every attempt.

## On the official faucet (`faucet.solana.com`)

The high-limit faucet authenticates with GitHub and its backend tiers by
**account reputation** — age, public repos, followers. Brand-new accounts
with no public footprint are commonly rejected (it's an anti-sybil
measure, not a bug). If yours is rejected, use a more established GitHub
account, or a tweet-gated faucet, and let the accumulate loop above do
the rest.

## Notes

- Devnet SOL has no value and can't move to mainnet. These scripts are
  dev-tooling only.
- Nothing here needs a framework — just the Solana CLI on `PATH`.

MIT licensed.
