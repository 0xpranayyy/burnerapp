/** Codes the app turns into words. Keep in step with `SignerError.Code` in Swift. */
export type Code =
  | 'WRONG_PIN' | 'LOCKED' | 'WRONG_CARD' | 'NOT_SET_UP' | 'NOT_BURNER'
  | 'TAG_LOST' | 'CANCELLED' | 'BAD_REQUEST' | 'BAD_SIGNATURE' | 'CARD_ERROR' | 'UNEXPECTED'
  | 'NETWORK' | 'INVALID' | 'PIN_UNSURE';

export class SignerError extends Error {
  constructor(readonly code: Code, message: string) {
    super(message);
  }
}

export function toFailure(err: any): { code: Code; message: string } {
  if (err instanceof SignerError) return { code: err.code, message: err.message };
  // viem wraps errors, sometimes several deep.
  for (let e = err?.cause, i = 0; e && i < 6; e = e.cause, i++) {
    if (e instanceof SignerError) return { code: e.code, message: e.message };
  }
  const message = String(err?.shortMessage ?? err?.message ?? err);
  // libHaLo puts the card's error code in `name` and the class in `errorName`.
  if (err?.errorName === 'HaloTagError') {
    switch (err.name) {
      case 'ERROR_CODE_WRONG_PWD': return { code: 'WRONG_PIN', message };
      case 'ERROR_CODE_TOO_MANY_AUTH_FAILS':
        return { code: 'LOCKED', message: "This card has locked its key for good after too many wrong PINs. It can't sign any more." };
      case 'ERROR_CODE_AUTH_SOFT_LOCKED':
      case 'ERROR_CODE_AUTH_HW_LOCKED':
        return { code: 'LOCKED', message: 'This card has paused its PIN and needs unlocking first. Open BurnerOS to do that.' };
      default: return { code: 'CARD_ERROR', message: `${err.name}: ${message}` };
    }
  }
  if (message.includes('Failed to select HaLo core')) return { code: 'NOT_BURNER', message };
  return { code: 'UNEXPECTED', message };
}
