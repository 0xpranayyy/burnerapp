// libBurner brings in Solana's client, which brings in rpc-websockets (LGPL). Matchhead never opens a Solana connection,
// so this stands in for it, and says so if anything ever tries.
export class CommonClient {
  constructor() {
    throw new Error('Solana connections are not included');
  }
}

export function WebSocket(): never {
  throw new Error('Solana connections are not included');
}
