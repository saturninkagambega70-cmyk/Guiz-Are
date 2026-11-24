# QuizArena — class quizzes (T17)

> **Pitch.** QuizArena lets a teacher create multiple-choice quizzes with a server-enforced timer, share
> them through a course code, and get automatic grading, per-question/per-student results and a
> leaderboard — while students take each quiz exactly once and answers never reach the client before
> submission.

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
- Design document: [`docs/design.pdf`](docs/design.pdf) _TODO (M1)_

## Run everything locally in under 10 minutes

```bash
# 1. API
cd api
cp .env.example .env        # set MONGODB_URI + secrets
npm ci
npm run dev                 # http://localhost:4000/health

# 2. App
cd ../app
flutter pub get
flutter run --dart-define=API_URL=http://10.0.2.2:4000
```

_Test accounts (seeded):_ _TODO (M2)_

## API endpoints

See [`api/requests.http`](api/requests.http) for the full, runnable list.
Full table _TODO (M1 — design document)._

## Project structure

```
project-root/
  api/                  Node.js API (src/, test/, package.json, .env.example)
  app/                  Flutter app (lib/, test/, pubspec.yaml)
  docs/                 design.pdf, report.pdf, slides.pdf, screenshots/, REQUIREMENTS.md
  .github/workflows/    CI pipeline
  README.md
```

## Requirements traceability

Every requirement from the Project Book (A1–A14, F1–F14, P1–P5, core features and server rules)
is tracked in [`docs/REQUIREMENTS.md`](docs/REQUIREMENTS.md).

## Known limitations

- _TODO (M4)_

## Note on AI assistance

AI assistants were used for scaffolding and boilerplate; every line is reviewed, understood, tested
and explainable by each team member (Project Book §8). This will be detailed in the final report.
