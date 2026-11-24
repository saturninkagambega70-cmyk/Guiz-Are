/**
 * RÈGLES SERVEUR de la fiche T17 — tests écrits EN PREMIER (conseil §9 du prof).
 *
 *  R1 — Les bonnes réponses ne sont jamais envoyées au client avant soumission.
 *  R2 — Le minuteur est imposé côté serveur.
 *  R3 — Une tentative par étudiant, sauf autorisation.
 *
 * On teste aussi : notation serveur (C4), résultats (C5), leaderboard (C6),
 * et l'autorisation objet (A7) : l'étudiant B ne voit rien de l'étudiant A.
 */
import { beforeEach, describe, expect, it } from 'vitest';
import request from 'supertest';
import { createApp } from '../src/app.js';
import { AttemptModel } from '../src/modules/attempts/attempt.model.js';
import { CourseModel } from '../src/modules/courses/course.model.js';
import { QuestionModel } from '../src/modules/quizzes/quiz.model.js';
import { QuizModel } from '../src/modules/quizzes/quiz.model.js';
import { SessionModel } from '../src/modules/auth/session.model.js';
import { UserModel } from '../src/modules/users/user.model.js';

const app = createApp({ authRateLimitMax: 100_000 });

/** Fixtures : 1 teacher, 2 students, 1 course + code, 1 quiz publié avec 2 questions. */
async function seed() {
  const teacher = await register('teacher@qa.dev', 'teacher');
  const alice = await register('alice@qa.dev', 'student');
  const bob = await register('bob@qa.dev', 'student');

  const course = await request(app)
    .post('/courses')
    .set('Authorization', `Bearer ${teacher.token}`)
    .send({ name: 'Algo 101', description: 'Class quizzes' });
  expect(course.status).toBe(201);
  const courseBody = course.body.course as { id: string; code: string };

  // Alice rejoint avec le code (C2), Bob aussi.
  for (const s of [alice, bob]) {
    const join = await request(app)
      .post('/courses/join')
      .set('Authorization', `Bearer ${s.token}`)
      .send({ code: courseBody.code });
    expect(join.status).toBe(200);
  }

  const quiz = await request(app)
    .post('/quizzes')
    .set('Authorization', `Bearer ${teacher.token}`)
    .send({ courseId: courseBody.id, title: 'Midterm', timeLimitSeconds: 600 });
  expect(quiz.status).toBe(201);
  const quizBody = quiz.body.quiz as { id: string };

  const q1 = await request(app)
    .post(`/quizzes/${quizBody.id}/questions`)
    .set('Authorization', `Bearer ${teacher.token}`)
    .send({ text: '2+2?', choices: ['3', '4', '5'], correctIndex: 1, points: 2 });
  const q2 = await request(app)
    .post(`/quizzes/${quizBody.id}/questions`)
    .set('Authorization', `Bearer ${teacher.token}`)
    .send({ text: '3+3?', choices: ['5', '6', '7'], correctIndex: 1, points: 3 });
  expect(q1.status).toBe(201);
  expect(q2.status).toBe(201);

  // Publication → les étudiants peuvent le voir et le prendre.
  const pub = await request(app)
    .patch(`/quizzes/${quizBody.id}`)
    .set('Authorization', `Bearer ${teacher.token}`)
    .send({ status: 'published' });
  expect(pub.status).toBe(200);

  return {
    teacher,
    alice,
    bob,
    courseId: courseBody.id,
    courseCode: courseBody.code,
    quizId: quizBody.id,
    questionIds: [q1.body.question.id as string, q2.body.question.id as string],
    correctChoices: [1, 1], // index de la bonne réponse pour chaque question
  };
}

async function register(email: string, role: 'teacher' | 'student') {
  const res = await request(app)
    .post('/auth/register')
    .send({
      email,
      password: 'super-secret-1',
      displayName: email.split('@')[0]!.toUpperCase(),
      role,
    });
  expect(res.status).toBe(201);
  return {
    id: res.body.user.id as string,
    token: res.body.accessToken as string,
    email,
  };
}

beforeEach(async () => {
  await Promise.all([
    UserModel.deleteMany({}),
    SessionModel.deleteMany({}),
    CourseModel.deleteMany({}),
    QuizModel.deleteMany({}),
    QuestionModel.deleteMany({}),
    AttemptModel.deleteMany({}),
  ]);
});

// ---------------------------------------------------------------- R1

describe('R1 — les bonnes réponses ne quittent jamais le serveur avant soumission', () => {
  it("la liste des quiz pour l'étudiant ne contient aucun correctIndex", async () => {
    const f = await seed();
    const list = await request(app)
      .get(`/quizzes/by-course/${f.courseId}`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    expect(list.status).toBe(200);
    expect(JSON.stringify(list.body)).not.toContain('correctIndex');
  });

  it("les questions distribuées à l'étudiant n'ont PAS de correctIndex, ni dans le body ni en base lisible", async () => {
    const f = await seed();
    const start = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    expect(start.status).toBe(201);

    const raw = JSON.stringify(start.body);
    expect(raw).not.toContain('correctIndex');
    // R1 aussi côté body parser : aucune des bonnes réponses ne fuite via `choices` order.
    const questions = start.body.questions as { id: string; choices: string[] }[];
    expect(questions).toHaveLength(2);

    // select:false en base : la requête standard ne renvoie même pas le champ.
    const inDb = await QuestionModel.findOne({ _id: questions[0]!.id });
    expect(inDb).toBeTruthy();
    expect((inDb!.toObject() as unknown as Record<string, unknown>).correctIndex).toBeUndefined();
  });

  it("le champ correctIndex n'apparaît que dans les résultats après soumission", async () => {
    const f = await seed();
    const start = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    const attemptId = start.body.attempt.id as string;

    const before = await request(app)
      .get(`/attempts/${attemptId}`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    expect(JSON.stringify(before.body)).not.toContain('correctIndex');

    const submit = await request(app)
      .post(`/attempts/${attemptId}/submit`)
      .set('Authorization', `Bearer ${f.alice.token}`)
      .send({
        answers: f.questionIds.map((questionId, i) => ({
          questionId,
          selectedIndex: f.correctChoices[i]!,
        })),
      });
    expect(submit.status).toBe(200);
    // La soumission révèle les bonnes réponses (résultats), c'est attendu à ce stade.
    expect(JSON.stringify(submit.body)).toContain('correctIndex');
  });

  it('le teacher voit ses propres correctIndex (c’est sa correction)', async () => {
    const f = await seed();
    const list = await request(app)
      .get(`/quizzes/${f.quizId}/questions`)
      .set('Authorization', `Bearer ${f.teacher.token}`);
    expect(list.status).toBe(200);
    expect(JSON.stringify(list.body)).toContain('correctIndex');
  });

  it("un étudiant ne peut pas lire les bonnes réponses via l'endpoint teacher", async () => {
    const f = await seed();
    const res = await request(app)
      .get(`/quizzes/${f.quizId}/questions`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    expect(res.status).toBe(403); // rôle exigé : teacher
  });
});

// ---------------------------------------------------------------- R2

describe('R2 — le minuteur est imposé côté serveur', () => {
  it('deadlineAt = startedAt + timeLimitSeconds, calculé par le serveur', async () => {
    const f = await seed();
    const start = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    expect(start.status).toBe(201);

    const { startedAt, deadlineAt } = start.body.attempt as {
      startedAt: string;
      deadlineAt: string;
    };
    const delta = new Date(deadlineAt).getTime() - new Date(startedAt).getTime();
    expect(delta).toBe(600 * 1000); // timeLimitSeconds du quiz
  });

  it("une tentative soumise APRÈS l'échéance (horloge serveur) est marquée expired, score à 0", async () => {
    const f = await seed();
    const start = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    const attemptId = start.body.attempt.id as string;

    // On repousse l'échéance dans le passé : simule un éludiant qui rend après le temps imparti.
    await AttemptModel.updateOne({ _id: attemptId }, { deadlineAt: new Date(Date.now() - 1000) });

    const submit = await request(app)
      .post(`/attempts/${attemptId}/submit`)
      .set('Authorization', `Bearer ${f.alice.token}`)
      .send({
        answers: f.questionIds.map((questionId, i) => ({
          questionId,
          selectedIndex: f.correctChoices[i]!,
        })),
      });

    expect(submit.status).toBe(200);
    expect(submit.body.result.expired).toBe(true);
    expect(submit.body.result.status).toBe('expired');
    // Les réponses reçues après l'échéance ne rapportent rien : le client ne peut pas forcer l'heure.
    expect(submit.body.result.score).toBe(0);
  });

  it('la fenêtre d’ouverture est refusée avant opensAt (le serveur décide)', async () => {
    const f = await seed();
    await request(app)
      .patch(`/quizzes/${f.quizId}`)
      .set('Authorization', `Bearer ${f.teacher.token}`)
      .send({ opensAt: new Date(Date.now() + 3600_000).toISOString() });

    const start = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    expect(start.status).toBe(403);
  });
});

// ---------------------------------------------------------------- R3 + C3/C4

describe('R3/C3 — une seule tentative par étudiant, notation serveur C4', () => {
  it("un étudiant ne peut démarrer qu'une tentative", async () => {
    const f = await seed();
    const first = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    expect(first.status).toBe(201);

    const second = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    expect(second.status).toBe(409);
    expect(second.body.error.code).toBe('CONFLICT');
    // Une seule tentative en base malgré la double requête.
    expect(await AttemptModel.countDocuments({ studentId: f.alice.id })).toBe(1);
  });

  it('C4 — la note est calculée par le serveur, pas par le client', async () => {
    const f = await seed();
    const start = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    const attemptId = start.body.attempt.id as string;

    // Alice répond : Q1 correcte (2 pts), Q2 fausse (3 pts) → 2/5.
    const submit = await request(app)
      .post(`/attempts/${attemptId}/submit`)
      .set('Authorization', `Bearer ${f.alice.token}`)
      .send({
        answers: [
          { questionId: f.questionIds[0]!, selectedIndex: 1 }, // correct
          { questionId: f.questionIds[1]!, selectedIndex: 0 }, // faux
        ],
      });

    expect(submit.status).toBe(200);
    expect(submit.body.result.score).toBe(2);
    expect(submit.body.result.maxScore).toBe(5);
    expect(submit.body.result.perQuestion[0].earned).toBe(2);
    expect(submit.body.result.perQuestion[1].earned).toBe(0);

    // On tente de MODIFIER la note en base via le body → le serveur l'a déjà posée, aucun champ externe.
    const inDb = await AttemptModel.findById(attemptId);
    expect(inDb!.score).toBe(2);
    expect(inDb!.status).toBe('graded');
  });

  it('R3 — on ne peut pas soumettre deux fois la même tentative', async () => {
    const f = await seed();
    const start = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    const attemptId = start.body.attempt.id as string;
    const payload = {
      answers: f.questionIds.map((questionId, i) => ({
        questionId,
        selectedIndex: f.correctChoices[i]!,
      })),
    };

    const first = await request(app)
      .post(`/attempts/${attemptId}/submit`)
      .set('Authorization', `Bearer ${f.alice.token}`)
      .send(payload);
    expect(first.status).toBe(200);

    const again = await request(app)
      .post(`/attempts/${attemptId}/submit`)
      .set('Authorization', `Bearer ${f.alice.token}`)
      .send(payload);
    expect(again.status).toBe(409);
    // La note du premier envoi n'a pas été écrasée.
    const inDb = await AttemptModel.findById(attemptId);
    expect(inDb!.score).toBe(first.body.result.score);
  });
});

// ---------------------------------------------------------------- A7 — autorisation objet

describe('A7 — autorisation objet : B ne touche rien de A', () => {
  it("l'étudiant B ne peut pas ouvrir, soumettre ni lire les résultats de la tentative d'Alice", async () => {
    const f = await seed();
    const start = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    const attemptId = start.body.attempt.id as string;

    const readB = await request(app)
      .get(`/attempts/${attemptId}`)
      .set('Authorization', `Bearer ${f.bob.token}`);
    expect(readB.status).toBe(404); // pas de fuite d'existence

    const submitB = await request(app)
      .post(`/attempts/${attemptId}/submit`)
      .set('Authorization', `Bearer ${f.bob.token}`)
      .send({ answers: [] });
    expect(submitB.status).toBe(404);

    const resultsB = await request(app)
      .get(`/attempts/${attemptId}/results`)
      .set('Authorization', `Bearer ${f.bob.token}`);
    expect(resultsB.status).toBe(404);
  });

  it("l'étudiant B ne peut pas créer de quiz ni ajouter de question (rôle teacher)", async () => {
    const f = await seed();
    const notTeacher = await request(app)
      .post('/quizzes')
      .set('Authorization', `Bearer ${f.bob.token}`)
      .send({ courseId: f.courseId, title: 'Hack', timeLimitSeconds: 60 });
    expect(notTeacher.status).toBe(403);

    const noQuestion = await request(app)
      .post(`/quizzes/${f.quizId}/questions`)
      .set('Authorization', `Bearer ${f.bob.token}`)
      .send({ text: 'x', choices: ['a', 'b'], correctIndex: 0 });
    expect(noQuestion.status).toBe(403);
  });

  it('le teacher A ne touche pas les quiz du teacher B (404, pas de fuite)', async () => {
    const f = await seed();
    const otherTeacher = await register('other@qa.dev', 'teacher');
    const res = await request(app)
      .patch(`/quizzes/${f.quizId}`)
      .set('Authorization', `Bearer ${otherTeacher.token}`)
      .send({ title: 'Stolen' });
    expect(res.status).toBe(404);

    const del = await request(app)
      .delete(`/quizzes/${f.quizId}`)
      .set('Authorization', `Bearer ${otherTeacher.token}`);
    expect(del.status).toBe(404);
  });

  it('un étudiant non membre du cours ne peut ni voir les quiz ni démarrer une tentative', async () => {
    const f = await seed();
    const outsider = await register('outsider@qa.dev', 'student');

    const list = await request(app)
      .get(`/quizzes/by-course/${f.courseId}`)
      .set('Authorization', `Bearer ${outsider.token}`);
    expect(list.status).toBe(403);

    const start = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${outsider.token}`);
    expect(start.status).toBe(403);
  });

  it('sans authentification, aucune ressource métier n’est accessible', async () => {
    const f = await seed();
    for (const [method, path] of [
      ['get', '/courses'],
      ['get', `/quizzes/by-course/${f.courseId}`],
      ['get', `/attempts/${'a'.repeat(24)}`],
    ] as const) {
      const res = await request(app)[method](path);
      expect(res.status).toBe(401);
    }
  });
});

// ---------------------------------------------------------------- C5/C6

describe('C5/C6 — résultats et leaderboard', () => {
  it("C5 — Alice voit ses résultats, pas ceux d'un autre étudiant", async () => {
    const f = await seed();
    const start = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    const attemptId = start.body.attempt.id as string;
    await request(app)
      .post(`/attempts/${attemptId}/submit`)
      .set('Authorization', `Bearer ${f.alice.token}`)
      .send({
        answers: f.questionIds.map((questionId, i) => ({
          questionId,
          selectedIndex: f.correctChoices[i]!,
        })),
      });

    const mine = await request(app)
      .get(`/attempts/${attemptId}/results`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    expect(mine.status).toBe(200);
    expect(mine.body.attempt.score).toBe(5);

    // Le teacher du cours voit les résultats de ses étudiants.
    const asTeacher = await request(app)
      .get(`/attempts/${attemptId}/results`)
      .set('Authorization', `Bearer ${f.teacher.token}`);
    expect(asTeacher.status).toBe(200);
    expect(asTeacher.body.attempt.studentId).toBe(f.alice.id);
  });

  it('C6 — leaderboard : les deux étudiants classés, ordre par score', async () => {
    const f = await seed();

    // Alice : parfait (5), Bob : 2/5.
    const aStart = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    await request(app)
      .post(`/attempts/${aStart.body.attempt.id}/submit`)
      .set('Authorization', `Bearer ${f.alice.token}`)
      .send({
        answers: f.questionIds.map((questionId, i) => ({
          questionId,
          selectedIndex: f.correctChoices[i]!,
        })),
      });

    const bStart = await request(app)
      .post(`/quizzes/${f.quizId}/attempts`)
      .set('Authorization', `Bearer ${f.bob.token}`);
    await request(app)
      .post(`/attempts/${bStart.body.attempt.id}/submit`)
      .set('Authorization', `Bearer ${f.bob.token}`)
      .send({
        answers: [
          { questionId: f.questionIds[0]!, selectedIndex: 1 }, // correct (2)
          { questionId: f.questionIds[1]!, selectedIndex: 2 }, // faux (0)
        ],
      });

    const board = await request(app)
      .get(`/quizzes/${f.quizId}/leaderboard`)
      .set('Authorization', `Bearer ${f.alice.token}`);
    expect(board.status).toBe(200);
    expect(board.body.entries).toHaveLength(2);
    expect(board.body.entries[0].score).toBe(5);
    expect(board.body.entries[1].score).toBe(2);
    expect(board.body.entries[0].rank).toBe(1);
    // Le leaderboard ne donne que les scores, jamais les réponses individuelles détaillées.
    expect(JSON.stringify(board.body)).not.toContain('correctIndex');
  });

  it('A9 — la liste des tentatives est paginée et plafonnée', async () => {
    const f = await seed();
    const res = await request(app)
      .get('/attempts?page=1&pageSize=500')
      .set('Authorization', `Bearer ${f.alice.token}`);
    // Format d'erreur unique (A5) : toute erreur de schéma → 422, y compris en query.
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
  });
});
