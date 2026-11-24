/**
 * Point d'entrée : valide la config (A3), connecte MongoDB, démarre le serveur.
 */
import mongoose from 'mongoose';
import { createApp } from './app.js';
import { env } from './config/env.js';

async function main(): Promise<void> {
  await mongoose.connect(env.MONGODB_URI);

  console.log(`[db] connected → ${env.MONGODB_URI.replace(/\/\/[^@]+@/, '//***@')}`);

  const app = createApp();
  app.listen(env.PORT, () => {
    console.log(`[api] QuizArena API listening on http://localhost:${env.PORT} (${env.NODE_ENV})`);
  });
}

main().catch((err) => {
  console.error('[fatal]', err);
  process.exit(1);
});
