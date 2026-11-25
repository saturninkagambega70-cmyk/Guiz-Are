/**
 * Point d'entrée : valide la config (A3), connecte MongoDB, démarre le serveur.
 */
import mongoose from 'mongoose';
import { createApp } from './app.js';
import { LiveRooms } from './modules/live/live.ws.js';
import { env } from './config/env.js';

async function main(): Promise<void> {
  await mongoose.connect(env.MONGODB_URI);

  console.log(`[db] connected → ${env.MONGODB_URI.replace(/\/\/[^@]+@/, '//***@')}`);

  const app = createApp();
  const server = app.listen(env.PORT, () => {
    console.log(`[api] QuizArena API listening on http://localhost:${env.PORT} (${env.NODE_ENV})`);
  });

  // AD1 — WebSocket hub des live quiz (attend l'upgrade HTTP).
  LiveRooms.attach(server);
}

main().catch((err) => {
  console.error('[fatal]', err);
  process.exit(1);
});
