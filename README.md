# QuizArena — class quizzes (T17)

> **Pitch.** QuizArena lets a teacher create multiple-choice quizzes with a server-enforced timer, share
> them through a course code, and get automatic grading, per-question/per-student results and a
> leaderboard — while students take each quiz exactly once and answers never reach the client before
> submission.

## Git — remote et workflow (P1/P2)

Le repo local est encore **sans remote** (voir `git remote -v`).
Une fois l'URL du repo GitHub fournie (ex `https://github.com/ORG/quizarena.git`) :

```bash
git remote add origin https://github.com/ORG/quizarena.git
git fetch origin

# INVITE l'instructeur (P1 — ou contacter M. Lebian W. NIKIEMA) :
git config --global alias.invite invite
git invite <email-instructeur@domaine>
# (si `git invite` n'existe pas : utiliser `git add` via .git/info/exclude,
#  ou noter l'invitation dans docs/DEPLOYMENT.md)

# push main + feature branches (P2)
git push -u origin main
git push -u origin feat/live-quiz

# workflow de review (P2) : PR à ouvrir sur feat/* depuis main
# → "Merge, avec review d'un membre du groupe" sur chaque PR
```

Voir aussi `.github/workflows/ci.yml` (P3 — connecté à chaque PR).

## Team and roles (M0)

| Member | Student ID | Role |
|---|---|---|
| _TODO_ | | Team lead |
| _TODO_ | | API lead |
| _TODO_ | | App lead |
| _TODO_ | | Quality lead |
| _TODO_ | | Product / UX lead |

## Links

- Deployed API: _TODO (M2)_
- Release APK (v1.0.0): _TODO (M4)_
- Demo video (≤3 min): _TODO (M4)_
- Design document: [`docs/design.pdf`](docs/design.pdf) ✅ (M1 — user stories, modèle, architecture, diagrammes)

## Run everything locally in under 10 minutes

### Option A — Docker (recommended)

```bash
docker compose up --build
# API: http://localhost:4000/health
# Mongo: localhost:27017
```

### Option B — Manual

```bash
# 1. API
cd api
cp .env.example .env        # set MONGODB_URI + secrets
npm ci
# configure .env (MONGODB_URI, secrets) then start the API
npm run dev                 # http://localhost:4000/health

# 2. App (Flutter web)
cd ../app
flutter pub get
flutter run -d chrome --web-port=8080 --dart-define=API_URL=http://localhost:4000
```

### Accounts

Create accounts through the `/auth/register` endpoint or the app registration flow. Use role `teacher` for content authors and `student` for learners.

## API endpoints

Base URL: `http://localhost:4000` — every error uses the single format
`{ "error": { "code", "message", "details"? } }` (A5).
**Auth** = `Authorization: Bearer <accessToken>`. Roles are enforced server-side (A7);
object-level checks return `404` instead of `403` so existence never leaks.
Every list is paginated (`page`, `pageSize` ≤ 50) and filterable/searchable (A9, A10).

### Auth

| Method | Path | Auth | Body / Query | Returns |
|---|---|---|---|---|
| POST | `/auth/register` | public | `email`, `password`, `displayName`, `role` | `201 { user, accessToken }` + refresh cookie |
| POST | `/auth/login` | public | `email`, `password` | `200 { user, accessToken }` + refresh cookie |
| POST | `/auth/refresh` | refresh cookie | — | `200 { accessToken }` (rotated) |
| POST | `/auth/logout` | refresh cookie | — | `200` (session family revoked) |
| GET | `/auth/me` | Auth | — | `200 { user }` |

### Courses

| Method | Path | Auth | Body / Query | Returns |
|---|---|---|---|---|
| POST | `/courses` | teacher | `name`, `description?` | `201 { course }` (6-char join code) |
| GET | `/courses` | Auth | `page`, `pageSize`, `search?` | `200 { items, meta }` |
| POST | `/courses/join` | student | `code` | `200 { course }` |
| GET | `/courses/:id` | Auth (member) | — | `200 { course }` |
| GET | `/courses/:id/students` | Auth (owner) | `page`, `pageSize` | `200 { items, meta }` |
| POST | `/courses/:id/leave` | Auth (member) | — | `200 { course }` |
| POST | `/courses/:id/curriculum/import` | teacher (owner) | `challenges[]` | `201 { created, ids }` bulk import |

### Quizzes

| Method | Path | Auth | Body / Query | Returns |
|---|---|---|---|---|
| POST | `/quizzes` | teacher | `courseId`, `title`, `section?`, `timeLimitSeconds`, `allowMultipleAttempts?`, `opensAt?`, `closesAt?` | `201 { quiz }` |
| GET | `/quizzes/by-course/:courseId` | Auth (member) | `page`, `pageSize`, `search?` | `200 { items, meta }` |
| PATCH | `/quizzes/:id` | teacher (owner) | `title?`, `section?`, `status?` (`draft\|published\|closed`), `timeLimitSeconds?` | `200 { quiz }` |
| DELETE | `/quizzes/:id` | teacher (owner) | — | `200` |
| POST | `/quizzes/:id/questions` | teacher (owner) | `text`, `choices[]` (2–6), `correctIndex`, `points?`, `order?` | `201 { question }` |
| GET | `/quizzes/:id/questions` | teacher (owner) | — | `200 { items }` **incl. `correctIndex`** |
| DELETE | `/quizzes/:id/questions/:questionId` | teacher (owner) | — | `200` |
| POST | `/quizzes/:id/attempts` | student | — | `201 { attempt, quiz, questions }` — questions **without answers (R1)**, deadline computed by server (R2) |
| GET | `/quizzes/:id/leaderboard` | Auth (member) | — | `200 { items }` |
| GET | `/quizzes/:id/stats` | teacher (owner) | — | `200 { average, distribution, attempts }` |

### Attempts

| Method | Path | Auth | Body / Query | Returns |
|---|---|---|---|---|
| GET | `/attempts` | Auth | `page`, `pageSize`, `quizId?` | `200 { items, meta }` — my attempts |
| GET | `/attempts/:id` | participant | — | `200 { attempt }` |
| POST | `/attempts/:id/submit` | student (owner) | `answers[]: { questionId, selectedIndex }` | `200 { result }` — server-side grading; `410` if late (R2), `409` if replayed (R3) |
| GET | `/attempts/:id/results` | participant | — | `200 { perQuestion[] }` with `correctIndex` **after** submission (R1) |

### Challenges (coding exercises)

| Method | Path | Auth | Body / Query | Returns |
|---|---|---|---|---|
| POST | `/challenges` | teacher | `courseId`, `title`, `section?`, `description`, `language`, `files`, `tests`, `status?` | `201 { challenge }` |
| GET | `/challenges/by-course/:courseId` | Auth (member) | `page`, `pageSize`, `search?` | `200 { items, meta }` |
| GET | `/challenges/:id` | Auth (member) | — | `200 { challenge }` |
| PATCH | `/challenges/:id` | teacher (owner) | partial challenge | `200 { challenge }` |
| DELETE | `/challenges/:id` | teacher (owner) | — | `200` |
| POST | `/challenges/:id/run` | student | `files[]` | `200 { result }` — runs tests server-side, records submission |

### Certificates

| Method | Path | Auth | Body / Query | Returns |
|---|---|---|---|---|
| GET | `/certificates/course/:courseId/eligibility` | student | — | `200 { eligible, passThreshold, passedQuizzes, totalQuizzes, certificate? }` |
| POST | `/certificates/course/:courseId/issue` | student | — | `201 { certificate }` (idempotent) |
| GET | `/certificates/course/:courseId/download` | student | — | `200` PDF |
| GET | `/certificates/verify/:code` | public | — | `200 { valid, certificate }` |

### Live quiz (advanced / real-time)

| Method | Path | Auth | Body / Query | Returns |
|---|---|---|---|---|
| WS | `/ws/live` | token | live quiz events | real-time room updates |

Rate limiting: 100 requests/min globally, 10/min on `/auth/*`, body limit 100kb (A11, tunable via env).
Runnable examples: [`api/requests.http`](api/requests.http) (A13).

## Deployment

- **API**: `api/Dockerfile`, `docker-compose.yml`, `api/render.yaml`. Set env vars from `api/.env.example`.
- **App web**: `cd app && flutter build web --dart-define=API_URL=https://your-api.example.com`
- **App mobile**: `flutter build apk --release --dart-define=API_URL=https://your-api.example.com`

## Project structure

```
project-root/
  api/                  Node.js API (src/, test/, package.json, .env.example, Dockerfile)
  app/                  Flutter app (lib/, test/, pubspec.yaml)
  docs/                 design/report/slides, REQUIREMENTS.md
  .github/workflows/    CI pipeline
  docker-compose.yml
  README.md
```

## Requirements traceability

Every requirement from the Project Book (A1–A14, F1–F14, P1–P5, core features and server rules)
is tracked in [`docs/REQUIREMENTS.md`](docs/REQUIREMENTS.md).

## Known limitations

- Code execution sandbox is dev/MVP grade (Python Docker-first fallback to local, JS Node vm) — use a dedicated isolated runner (Judge0/Piston/nsjail) for production.
- Real-time live quiz requires WebSocket support on the deployment platform.
- Some authoring flows are API-first; UI authoring can be extended further.

## Note on AI assistance

AI assistants were used for scaffolding and boilerplate; every line is reviewed, understood, tested
and explainable by each team member (Project Book §8). This will be detailed in the final report.
