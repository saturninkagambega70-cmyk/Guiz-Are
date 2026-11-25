# QuizArena API — one-file HTTPS deploy guide (A14).

# Status (novembre 2026): render.yaml + GitHub Workflow deploy.yml prêts (A14).

# Le choix de la plateforme d'hébergement et des comptes Atlas/Render est la

#issu d'une décision à faire avec l'équipe — voir ci-dessous.

## Services requis (A14)

| Service                             | Type        | URL                                | État                                                                                        |
| ----------------------------------- | ----------- | ---------------------------------- | ------------------------------------------------------------------------------------------- |
| **MongoDB Atlas**                   | Database    | uri fournie par Atlas              | 🔲 optionnel — le seed tourne local avec `MongoMemoryServer` (api/scripts/seed.ts + vitest) |
| **Render** (ou Railway/Fly/OVH/EC2) | Web service | `https://quizarena-api.<host>.com` | 🔲 compte + propre                                                                          |

## Steps (à rédiger interactivement)

1. Créer un DB sur Atlas → copier `MONGODB_URI` (voir api/.env.example).
2. Créer un repo Render (➕ New → Web Service, connecter GitHub).
3. Brancher `api/` — region proche des étudiants (GCPus-central1+eu etc.).
4. Ajouter les secrets Render : ACCESS_TOKEN_SECRET, REFRESH_TOKEN_SECRET, MONGODB_URI, CORS_ORIGINS=https://quizarena-m1.pages.dev, PORT=10000, NODE_ENV=production.
5. Trigger deploy → URL Release (HTTPS automatic).
6. Ajouter l'URL au CORS_ORIGINS (step 4) après première déploiement.
7. Déploiement WebSocket : si Render, les WS sont supportés dès l'HTTPS d'abord (WS:// → wss).

## Validation (A14)

```
curl -sI https://<votre-api>/health   # 200 OK
```

## État de ce repo (2026-11-25)

- [ ] render.yaml (config fournie)
- [ ] GitHub Workflow deploy.yml (config fournie, cascade depuis le CI)
- [ ] Documentation du déploiement dans ce fichier
