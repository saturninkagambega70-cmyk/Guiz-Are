/**
 * Setup des tests : MongoDB éphémère en mémoire (aucune dépendance externe en CI),
 * variables d'env de test, nettoyage entre les suites.
 */
import { afterAll, beforeAll } from 'vitest';
import { MongoMemoryServer } from 'mongodb-memory-server';
import mongoose from 'mongoose';

process.env.NODE_ENV = 'test';
process.env.ACCESS_TOKEN_SECRET = 'test-access-secret-at-least-32-characters-long';
process.env.REFRESH_TOKEN_SECRET = 'test-refresh-secret-at-least-32-characters-long';
process.env.ACCESS_TOKEN_TTL = '15m';
process.env.REFRESH_TOKEN_TTL = '30d';
process.env.MONGODB_URI = 'mongodb://placeholder/quizarena-test'; // remplacé ci-dessous
// Ne pas spammer les logs de test.
process.env.CORS_ORIGINS = 'http://localhost:3000';
// Le rate limiting global est testé à part, avec une limite basse injectée dans createApp().
process.env.AUTH_RATE_LIMIT_MAX = '100000';
process.env.RATE_LIMIT_MAX = '100000';

let mongod: MongoMemoryServer | undefined;

beforeAll(async () => {
  mongod = await MongoMemoryServer.create();
  process.env.MONGODB_URI = mongod.getUri('quizarena-test');
  await mongoose.connect(process.env.MONGODB_URI);
}, 120_000);

afterAll(async () => {
  await mongoose.disconnect();
  await mongod?.stop();
});
