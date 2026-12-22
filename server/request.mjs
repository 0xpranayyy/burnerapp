// Creates a sample request and prints a QR code for the app.
//   REQUEST_TOKEN=... PUBLIC_URL=http://your-mac.local:8787 npm run request -- 0xYourBurnerAddress
import qr from 'qrcode-terminal';
import { isAddress } from 'viem';

const owner = process.argv[2];
if (!isAddress(owner ?? '')) {
  console.error('Usage: npm run request -- 0xYourBurnerAddress');
  process.exit(1);
}
const server = (process.env.PUBLIC_URL ?? 'http://localhost:8787').replace(/\/$/, '');
const typedData = {
  // Base Sepolia test USDC, so this sample can't touch real money.
  domain: { name: 'USDC', version: '2', chainId: 84532, verifyingContract: '0x036CbD53842c5426634e7929541eC2318f3dCF7e' },
  types: { Permit: [
    { name: 'owner', type: 'address' }, { name: 'spender', type: 'address' }, { name: 'value', type: 'uint256' },
    { name: 'nonce', type: 'uint256' }, { name: 'deadline', type: 'uint256' },
  ] },
  primaryType: 'Permit',
  message: {
    owner, spender: '0x000000000000000000000000000000000000dEaD', value: '25000000', nonce: '0',
    deadline: String(Math.floor(Date.now() / 1000) + 3600),
  },
};
const res = await fetch(`${server}/requests`, {
  method: 'POST',
  headers: { authorization: `Bearer ${process.env.REQUEST_TOKEN}`, 'content-type': 'application/json' },
  body: JSON.stringify({ label: 'Sample shop', typedData, signer: owner }),
});
const body = await res.json();
if (!res.ok) throw new Error(body.error);
const link = `matchhead://sign?request=${encodeURIComponent(body.url)}`;
qr.generate(link, { small: true });
console.log(link);
