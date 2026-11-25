import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    environment: 'node',
    include: ['test/**/*.test.ts'],
    setupFiles: ['test/setup.ts'],
    // mongodb-memory-server doit télécharger/charger son binaire la première fois.
    hookTimeout: 120_000,
    testTimeout: 30_000,
    // Les suites partagent un serveur Mongo unique → séquentielles.
    fileParallelism: false,
  },
});
