/**
 * Tests d'intégration — Live quiz (AD1) : routes HTTP + service + state.
 *
 * A12 : test d'autorisation par ressource (teacher ≠ teacher2, student ≠ other).
 */
import { beforeEach, describe, expect, it } from 'vitest';
import request from 'supertest';
import { createApp } from '../src/app.js';
import { QuizModel, QuestionModel } from '../src/modules/quizzes/quiz.model.js';
import { CourseModel } from '../src/modules/courses/course.model.js';
import { UserModel } from '../src/modules/users/user.model.js';
import type { Quiz } from '../src/modules/quizzes/quiz.model.js';

const app = createApp({ authRateLimitMax: 100_000 });

const TEAM_TOKEN = { accessToken: '' };
let quiz: Quiz;
let otherTeacher: { accessToken: string; id: string };
let student1: { accessToken: string; id: string };
let student2: { accessToken: string; id: string };

beforeEach(async () => {
  await Promise.all([
    QuizModel.deleteMany({}),
    QuestionModel.deleteMany({}),
    CourseModel.deleteMany({}),
    UserModel.deleteMany({}),
  ]);

  async function registerUser(
    email: string,
    displayName: string,
    role: 'teacher' | 'student',
  ): Promise<{ accessToken: string; id: string }> {
    const res = await request(app).post('/auth/register').send({
      email,
      password: 'password123',
      displayName,
      role,
    });
    expect(res.status).toBe(201);
    return { accessToken: res.body.accessToken, id: res.body.user.id };
  }

  const teacher = await registerUser('live-teacher@quiz.dev', 'Live Teacher', 'teacher');
  otherTeacher = await registerUser('live-teacher2@quiz.dev', 'Other Teacher', 'teacher');
  student1 = await registerUser('live-alice@quiz.dev', 'Alice Live', 'student');
  student2 = await registerUser('live-bob@quiz.dev', 'Bob Live', 'student');

  const course = await CourseModel.create({
    code: 'LIVE01',
    name: 'Live Course',
    teacherId: teacher.id,
    studentIds: [],
  });

  quiz = await QuizModel.create({
    courseId: course._id,
    teacherId: teacher.id,
    title: 'Live Quiz',
    description: '',
    timeLimitSeconds: 600,
    status: 'published',
  });
  await QuestionModel.create({
    quizId: quiz._id,
    text: 'What is 2+2?',
    choices: ['3', '4', '5'],
    correctIndex: 1,
    points: 1,
    order: 0,
  });

  // Join via l'endpoint /courses/join avec le rôle student (A2).
  const j1 = await request(app)
    .post('/courses/join')
    .set('Authorization', `Bearer ${student1.accessToken}`)
    .send({ code: 'LIVE01' });
  const j2 = await request(app)
    .post('/courses/join')
    .set('Authorization', `Bearer ${student2.accessToken}`)
    .send({ code: 'LIVE01' });
  if (j1.status !== 200 || j2.status !== 200)
    throw new Error(`join failed: ${j1.status} ${j1.text} ${j2.status} ${j2.text}`);

  Object.assign(TEAM_TOKEN, { accessToken: teacher.accessToken });
});

describe('POST /quizzes/:id/live/start', () => {
  it('teacher starts live → 201, status live, deadline SÉRIE (pas de deadline côté client)', async () => {
    const res = await request(app)
      .post(`/quizzes/${quiz._id}/live/start`)
      .set('Authorization', `Bearer ${TEAM_TOKEN.accessToken}`);

    expect(res.status).toBe(201);
    expect(res.body.status).toBe('live');
    expect(new Date(res.body.deadlineAt).getTime()).toBeGreaterThan(Date.now() + 590_000); // ~timeLimit
    // R1 : aucune correctIndex dans les questions diffusées
    for (const q of res.body.questions) {
      expect(q).not.toHaveProperty('correctIndex');
    }
  });

  it('student CANNOT start the live → 403 (A7 rôle)', async () => {
    const res = await request(app)
      .post(`/quizzes/${quiz._id}/live/start`)
      .set('Authorization', `Bearer ${student1.accessToken}`);
    expect(res.status).toBe(403);
  });

  it('ANOTHER teacher CANNOT start → 403 (A7 objet + rôle)', async () => {
    const res = await request(app)
      .post(`/quizzes/${quiz._id}/live/start`)
      .set('Authorization', `Bearer ${otherTeacher.accessToken}`);
    expect(res.status).toBe(403);
  });

  it('not authenticated → 401', async () => {
    const res = await request(app).post(`/quizzes/${quiz._id}/live/start`);
    expect(res.status).toBe(401);
  });
});

describe('POST /quizzes/:id/live/end', () => {
  it('teacher ends live → ok, status closed', async () => {
    await request(app)
      .post(`/quizzes/${quiz._id}/live/start`)
      .set('Authorization', `Bearer ${TEAM_TOKEN.accessToken}`);
    const res = await request(app)
      .post(`/quizzes/${quiz._id}/live/end`)
      .set('Authorization', `Bearer ${TEAM_TOKEN.accessToken}`);
    expect(res.status).toBe(200);
    const q = await QuizModel.findById(quiz._id);
    expect(q?.status).toBe('closed');
  });

  it('other teacher CANNOT end → 403 (A7 objet + rôle)', async () => {
    await request(app)
      .post(`/quizzes/${quiz._id}/live/start`)
      .set('Authorization', `Bearer ${TEAM_TOKEN.accessToken}`);
    const res = await request(app)
      .post(`/quizzes/${quiz._id}/live/end`)
      .set('Authorization', `Bearer ${otherTeacher.accessToken}`);
    expect(res.status).toBe(403);
  });
});

describe('GET /quizzes/:id/live/state', () => {
  it('student member sees live state (deadline + questions sans correctIndex)', async () => {
    await request(app)
      .post(`/quizzes/${quiz._id}/live/start`)
      .set('Authorization', `Bearer ${TEAM_TOKEN.accessToken}`);
    const res = await request(app)
      .get(`/quizzes/${quiz._id}/live/state`)
      .set('Authorization', `Bearer ${student1.accessToken}`);
    expect(res.status).toBe(200);
    expect(res.body.status).toBe('live');
    expect(res.body.questions[0]).not.toHaveProperty('correctIndex');
  });

  it("student from ANOTHER course → 404 (A7 anti-fuite d'existence)", async () => {
    await request(app)
      .post(`/quizzes/${quiz._id}/live/start`)
      .set('Authorization', `Bearer ${TEAM_TOKEN.accessToken}`);
    // On crée un autre user non-membre.
    const outsider = await request(app).post('/auth/register').send({
      email: 'live-outsider@quiz.dev',
      password: 'password123',
      displayName: 'Outsider',
      role: 'student',
    });
    const res = await request(app)
      .get(`/quizzes/${quiz._id}/live/state`)
      .set('Authorization', `Bearer ${outsider.body.accessToken}`);
    expect(res.status).toBe(404);
  });
});
