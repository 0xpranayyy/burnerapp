// libHaLo imports Node's crypto for key generation and attestation, which this app never does.
// Fail loudly if that ever changes.
const unavailable = (name: string) => () => { throw new Error(`crypto.${name} is not available here.`); };
export const randomBytes = unavailable('randomBytes');
export const createHash = unavailable('createHash');
export const webcrypto = undefined;
export default { randomBytes, createHash, webcrypto };
