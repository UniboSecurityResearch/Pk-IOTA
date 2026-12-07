#!/usr/bin/env python3
"""Fees of the Pk-IOTA administrator transactions on the IOTA testnets (N1).

usage: ledger_cost.py EVM_ADMIN_ACTIONS.jsonl MOVE_ADMIN_ACTIONS.jsonl OUT.csv
  (the admin_actions.jsonl of the evm-testnet and move-testnet runs of
  run_pkiota_e2e.sh)

EVM (IOTA EVM testnet): gas_used is in admin_actions.jsonl; the fee is
gas_used x effective gas price, read from the receipt (eth_getTransactionReceipt).
Move (IOTA Rebased testnet): gasUsed of the effects (iota_getTransactionBlock).
Read-only JSON-RPC calls; output: CSV per transaction + summary.
"""
import csv, json, statistics as st, sys, time, urllib.request

EVM_RPC = "https://json-rpc.evm.testnet.iota.cafe"
MOVE_RPC = "https://api.testnet.iota.cafe"


def rpc(url, method, params):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode()
    for attempt in range(5):
        try:
            req = urllib.request.Request(url, body, {"Content-Type": "application/json", "User-Agent": "python-urllib"})
            with urllib.request.urlopen(req, timeout=30) as r:
                out = json.load(r)
            if "result" in out:
                return out["result"]
            raise RuntimeError(out.get("error"))
        except Exception as e:  # noqa: BLE001
            if attempt == 4:
                raise
            time.sleep(2 * (attempt + 1))


def main(evm_log, move_log, out_csv):
    rows = []
    for line in open(evm_log):
        a = json.loads(line)
        if not a.get("ok") or a["action"] not in ("deploy", "issue", "revoke"):
            continue
        rc = rpc(EVM_RPC, "eth_getTransactionReceipt", [a["tx"]])
        gas = int(rc["gasUsed"], 16)
        price = int(rc.get("effectiveGasPrice", "0x0"), 16)
        rows.append({"backend": "evm", "action": a["action"], "label": a.get("label", ""), "tx": a["tx"],
                     "der_len": a.get("der_len", ""), "gas_used": gas, "gas_price": price,
                     "fee_nano_iota": gas * price / 1e9,  # 18 decimals on L2: wei -> nano (1e-9 IOTA)
                     "computation": "", "storage": "", "rebate": ""})
    for line in open(move_log):
        a = json.loads(line)
        if not a.get("ok") or a["action"] not in ("publish", "issue", "revoke"):
            continue
        tx = rpc(MOVE_RPC, "iota_getTransactionBlock", [a["tx"], {"showEffects": True}])
        g = tx["effects"]["gasUsed"]
        comp, stor, reb = int(g["computationCost"]), int(g["storageCost"]), int(g["storageRebate"])
        rows.append({"backend": "move", "action": a["action"], "label": a.get("label", ""), "tx": a["tx"],
                     "der_len": a.get("der_len", ""), "gas_used": "", "gas_price": "",
                     "fee_nano_iota": comp + stor - reb, "computation": comp, "storage": stor, "rebate": reb})
    with open(out_csv, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)
    for b in ("evm", "move"):
        for act in ("deploy", "publish", "issue", "revoke"):
            sel = [r for r in rows if r["backend"] == b and r["action"] == act]
            if not sel:
                continue
            fees = [r["fee_nano_iota"] for r in sel]
            extra = ""
            if b == "evm":
                extra = f" gas mean {st.mean(r['gas_used'] for r in sel):.0f}"
            else:
                extra = (f" comp {st.mean(r['computation'] for r in sel):.0f} storage {st.mean(r['storage'] for r in sel):.0f}"
                         f" rebate {st.mean(r['rebate'] for r in sel):.0f}")
            print(f"{b:5} {act:8} n={len(sel):3} fee nanoIOTA mean {st.mean(fees):.0f} min {min(fees):.0f} max {max(fees):.0f}{extra}")


if __name__ == "__main__":
    main(*sys.argv[1:4])
