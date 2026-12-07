// Fund an IOTA EVM testnet address with free test tokens: deposit IOTA from
// an L1 testnet key on the IOTA EVM testnet (L2) to the given EVM address
// (ISC accounts::transferAllowanceTo), as in the @iota/isc-sdk example.
//
//   node fund_evm.mjs <0xEvmAddress> [amount IOTA, default 5] [iota.keystore]
//   FUND_DRY_RUN=1 node fund_evm.mjs ...   (simulate the deposit, send nothing)
//
// With a keystore (written by `iota client`), its first key pays: fund that
// L1 address beforehand at https://faucet.testnet.iota.cafe (the testnet
// faucet API was replaced by a website with a captcha in October 2026).
// Without one, a throwaway key asks the faucet API, which still works on
// networks that have it.
//
// Testnet tokens have no value. Never use this with mainnet settings.
import {
    AccountsContractMethod,
    CoreContract,
    getHname,
    IscTransaction,
    L2_FROM_L1_GAS_BUDGET,
} from '@iota/isc-sdk';
import { IOTA_TYPE_ARG } from '@iota/iota-sdk/utils';
import { decodeIotaPrivateKey } from '@iota/iota-sdk/cryptography';
import { Ed25519Keypair } from '@iota/iota-sdk/keypairs/ed25519';
import { requestIotaFromFaucet } from '@iota/iota-sdk/faucet';
import { IotaClient } from '@iota/iota-sdk/client';
import { readFileSync } from 'node:fs';

const L1 = {
    networkName: 'testnet',
    rpcUrl: 'https://indexer.testnet.iota.cafe',
    faucetUrl: 'https://faucet.testnet.iota.cafe',
    chainId: '0x2f11f5ea9d3c093c9cc2e329cf92e05aa00ac052ada96c4c14a2f6869a7cbcaf',
    packageId: '0x1e6e060b87f55acc0a7632acab9cf5712ff01643f8577c9a6f99ebd1010e3f4c',
};

const evm = process.argv[2];
const iota = Number(process.argv[3] ?? 5);
const keystore = process.argv[4];
if (!/^0x[0-9a-fA-F]{40}$/.test(evm ?? '') || !(iota > 0 && iota <= 10)) {
    console.error('usage: node fund_evm.mjs <0xEvmAddress> [amount IOTA, 1..10]');
    process.exit(2);
}
const client = new IotaClient({ url: L1.rpcUrl });
let keypair;
if (keystore) {
    // iota.keystore, version 2: {version, keys: [{alias, address, key: {type,
    // value: "iotaprivkey1..."}}]}; version 1: JSON array of
    // base64(flag || 32-byte secret), flag 0 = ed25519
    const ks = JSON.parse(readFileSync(keystore, 'utf8'));
    if (Array.isArray(ks)) {
        const raw = Buffer.from(ks[0], 'base64');
        if (raw[0] !== 0) throw new Error('first keystore key is not ed25519');
        keypair = Ed25519Keypair.fromSecretKey(raw.subarray(1));
    } else {
        const entry = ks.keys?.[0];
        const { schema, secretKey } = decodeIotaPrivateKey(entry?.key?.value ?? '');
        if (schema !== 'ED25519') throw new Error('first keystore key is not ed25519');
        keypair = Ed25519Keypair.fromSecretKey(secretKey);
        if (entry.address && entry.address !== keypair.toIotaAddress()) {
            throw new Error('keystore address does not match its key');
        }
    }
} else {
    keypair = new Ed25519Keypair();
}
const address = keypair.toIotaAddress();
if (!keystore) {
    await requestIotaFromFaucet({ host: L1.faucetUrl, recipient: address });
}
// wait for the faucet coin
for (let i = 0; i < 30; i++) {
    const b = await client.getBalance({ owner: address });
    if (BigInt(b.totalBalance) > 0n) break;
    await new Promise((r) => setTimeout(r, 2000));
}
const amount = BigInt(Math.round(iota * 1e9));
const tx = new IscTransaction(L1);
const bag = tx.newBag();
const coin = tx.coinFromAmount({ amount: amount + L2_FROM_L1_GAS_BUDGET });
tx.placeCoinInBag({ coin, bag });
tx.createAndSendToEvm({
    bag,
    transfers: [[IOTA_TYPE_ARG, amount]],
    address: evm,
    accountsContract: getHname(CoreContract.Accounts),
    accountsFunction: getHname(AccountsContractMethod.TransferAllowanceTo),
});
const transaction = tx.build();
transaction.setSender(address);
const bytes = await transaction.build({ client });
if (process.env.FUND_DRY_RUN === '1') {
    // simulate only: nothing is signed or sent
    const r = await client.dryRunTransactionBlock({ transactionBlock: bytes });
    console.log(JSON.stringify({ dry_run: true, l1_sender: address, evm, amount_iota: iota,
        status: r.effects.status, gas_used: r.effects.gasUsed }));
    process.exit(r.effects.status.status === 'success' ? 0 : 1);
}
const res = await client.signAndExecuteTransaction({ signer: keypair, transaction, options: { showEffects: true } });
console.log(JSON.stringify({ l1_sender: address, evm, amount_iota: iota, digest: res.digest,
    status: res.effects?.status?.status }));
