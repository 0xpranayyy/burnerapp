import { createApp } from './app.mjs';

const port = Number(process.env.PORT ?? 8787);
const publicURL = (process.env.PUBLIC_URL ?? `http://localhost:${port}`).replace(/\/$/, '');
createApp({ token: process.env.REQUEST_TOKEN, publicURL }).listen(port, () => {
  console.log(`Listening on ${port}. Phones will be sent to ${publicURL}`);
});
