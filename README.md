# EtherHiding Lab

![EtherHiding Lab](docs/banner.svg)

A tiny, fully local lab that reproduces the *connection* part of **EtherHiding**: the malware technique where the address of a command-and-control (C2) server is stored inside a smart contract on a public blockchain instead of being hardcoded in the malware.

It exists so I could watch the mechanism work: a victim resolving its C2 from the chain, and an attacker rotating that C2 with a single on-chain write while the victim keeps running untouched.

> **This is a study lab.** Everything runs on an isolated Docker network against a throwaway local blockchain. The "payload" is a one-line `echo` that the victim only prints, never executes. Nothing here reaches the real internet, a real chain, or a real host. Don't repurpose it against anything you don't own.

## What EtherHiding is

Classic C2 bakes the server address into the malware. Defenders find that address, take down the domain or IP, and the botnet is orphaned.

EtherHiding moves the address onto a blockchain:

- The attacker deploys a contract that holds the C2 URL in a public field.
- The victim reads that field with `eth_call`, a read-only query that costs no gas, creates no transaction, and leaves no on-chain trace.
- To rotate the C2, the attacker sends one signed transaction that rewrites the field. Every victim picks up the new address on its next read, with no update pushed to any host.

Taking down a C2 server does nothing: the victims point at the contract, not at the server. There's no domain to seize and no central list to pull.

## Architecture

```
            deploy / setC2()                eth_call (free, no tx)
 Attacker ────────────────────▶ Blockchain ◀────────────────────── Victim
 (signed tx, costs gas)         Dropper.c2                             │
                                  = "http://c2:8080/stage2"            │ beacon (HTTP GET)
                                                                       ▼
                                                                   C2 server
```

Four containers on one Docker network:

| Service  | Role                                                        | Image               |
|----------|-------------------------------------------------------------|---------------------|
| `chain`  | Local EVM node (anvil), standing in for BSC/Ethereum        | `foundry`           |
| `deploy` | One-shot: publishes the C2 address inside the contract      | `foundry`           |
| `c2`     | First C2 server, hosts the second-stage payload             | `python:3-alpine`   |
| `c2b`    | Backup C2 the attacker rotates to                           | `python:3-alpine`   |
| `victim` | Compromised host: reads the C2 from the chain, then beacons | `foundry` (cast + bash) |

The contract lands at the deterministic first-deploy address `0x5FbDB2315678afecb367f032d93F642f64180aa3`, so the victim can hardcode it with no shared state.

## Run it

```bash
docker compose up -d
docker compose logs -f victim
```

You'll see the victim resolve the C2 from the chain on every beacon, then fetch and print the stage-2 payload:

```
[victim] eth_call -> C2 = http://c2:8080/stage2
[victim] fetched stage2 payload (NOT executed):
[payload] hello from C2 -- this is where real malware would run commands
```

## Rotate the C2

This is the interesting half. The attacker sends one signed transaction to rewrite the address on-chain:

```bash
docker compose exec chain cast send \
  0x5FbDB2315678afecb367f032d93F642f64180aa3 \
  "setC2(string)" "http://c2b:8080/stage2" \
  --rpc-url http://localhost:8545 \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
```

Watch the victim logs: within one beacon it reads the new value and migrates to `c2b` on its own. Its code never changed. Point it back by running the same command with `http://c2:8080/stage2`.

## Read the C2 yourself (the free part)

```bash
docker compose exec chain cast call \
  0x5FbDB2315678afecb367f032d93F642f64180aa3 \
  "c2()(string)" --rpc-url http://localhost:8545
```

That's a pure `eth_call`: no gas, no transaction, no new block. It's the same call the victim makes, and it's why reading a C2 from the chain is cheap and silent while rotating it costs the attacker one transaction.

## Layout

```
contract/src/Dropper.sol   the contract: holds c2, setC2() rotates it
c2/stage2                  first C2 payload (inert)
c2b/stage2                 rotated C2 payload (inert)
victim/beacon.sh           resolve C2 via eth_call, then beacon over /dev/tcp
docker-compose.yml         the four services
```

## Teardown

```bash
docker compose down
```

## Credits

EtherHiding was documented by Google/Mandiant's threat intelligence team. This lab is my own minimal reconstruction of the connection mechanism for learning purposes. It uses no real malware and no real infrastructure.
