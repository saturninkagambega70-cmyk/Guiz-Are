/**
 * Routes Course (A2). Toutes les routes protégées passent par requireAuth (A7).
 * Table d'endpoints documentée dans README.md + requests.http (A13).
 */
import { Router } from 'express';
import { z } from 'zod';
import { optionalAuth, requireAuth, requireRole } from '../../core/authMiddleware.js';
import { AppError } from '../../core/errors.js';
import { param } from '../../core/http.js';
import { validate } from '../../core/validate.js';
import { ChallengeModel } from '../challenges/challenge.model.js';
import { LessonModel } from '../lessons/lesson.model.js';
import { QuestionModel, QuizModel } from '../quizzes/quiz.model.js';
import { courseService, type Actor } from './course.service.js';

const router = Router();
const actorOf = (req: { auth?: Actor }): Actor => req.auth!;

const paginationQuery = z.object({
  page: z.coerce.number().int().min(1).optional(),
  pageSize: z.coerce.number().int().min(1).max(50).optional(),
  search: z.string().max(80).optional(),
});

const createSchema = z.object({
  name: z.string().trim().min(2).max(120),
  description: z.string().trim().max(500).optional(),
});

const joinSchema = z.object({
  code: z.string().trim().min(6).max(6),
});

// POST /courses — teacher only (A7 rôle)
router.post('/', requireAuth, requireRole('teacher'), validate('body', createSchema), async (req, res, next) => {
  try {
    const course = await courseService.create(actorOf(req), req.body);
    res.status(201).json({ course });
  } catch (err) {
    next(err);
  }
});

// GET /courses — mes cours, paginés, avec recherche (A9)
router.get('/', optionalAuth, validate('query', paginationQuery), async (req, res, next) => {
  try {
    res.json(await courseService.listMine(req.auth ?? null, req.query));
  } catch (err) {
    next(err);
  }
});

// POST /courses/join — C2 : rejoindre par code
router.post(
  '/join',
  requireAuth,
  requireRole('student'),
  validate('body', joinSchema),
  async (req, res, next) => {
    try {
      const course = await courseService.joinByCode(actorOf(req), req.body.code);
      res.json({ course });
    } catch (err) {
      next(err);
    }
  },
);

// GET /courses/:id — A7 objet : propriétaire ou membre uniquement
router.get('/:id', optionalAuth, async (req, res, next) => {
  try {
    res.json({ course: await courseService.getById(req.auth ?? null, param(req, 'id')) });
  } catch (err) {
    next(err);
  }
});

// GET /courses/:id/students — membres (A7)
router.get('/:id/students', requireAuth, async (req, res, next) => {
  try {
    res.json(await courseService.listStudents(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

// POST /courses/:id/leave — le membre se retire, ou le teacher peut aussi
router.post('/:id/leave', requireAuth, async (req, res, next) => {
  try {
    res.json(await courseService.leave(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

const importSchema = z.object({
  challenges: z.array(z.object({
    title: z.string().trim().min(2).max(120),
    description: z.string().trim().max(5000).optional(),
    section: z.string().trim().min(1).max(120).optional(),
    language: z.enum(['html','css','js','python']),
    files: z.array(z.object({ name: z.string(), content: z.string(), editable: z.boolean() })).min(1),
    tests: z.array(z.object({ id: z.string(), text: z.string(), code: z.string() })).min(1),
    order: z.number().int().min(0).optional(),
    status: z.enum(['draft','published']).optional(),
  })).optional(),
  quizzes: z.array(z.object({
    title: z.string().trim().min(2).max(120),
    description: z.string().trim().max(1000).optional(),
    section: z.string().trim().min(1).max(120).optional(),
    timeLimitSeconds: z.coerce.number().int().min(10).max(7200).default(300),
    allowMultipleAttempts: z.boolean().optional(),
    status: z.enum(['draft','published']).optional(),
    questions: z.array(z.object({
      text: z.string().trim().min(1).max(1000),
      choices: z.array(z.string().trim().min(1).max(500)).min(2).max(6),
      correctIndex: z.coerce.number().int().min(0),
      points: z.coerce.number().int().min(1).max(100).optional(),
    })).min(1),
  })).optional(),
  lessons: z.array(z.object({
    title: z.string().trim().min(2).max(120),
    content: z.string().max(20000).optional(),
    section: z.string().trim().min(1).max(120).optional(),
    order: z.number().int().min(0).optional(),
    status: z.enum(['draft','published']).optional(),
  })).optional(),
});

// POST /courses/:id/curriculum/import — teacher imports challenges in bulk
router.post('/:id/curriculum/import', requireAuth, requireRole('teacher'), validate('body', importSchema), async (req, res, next) => {
  try {
    const actor = actorOf(req);
    const courseId = param(req, 'id');
    const course = await courseService.assertAccess(actor, courseId);
    if (String(course.teacherId) !== actor.userId) throw AppError.forbidden('You can only import into your own course');
    const body = req.body as { challenges?: any[]; quizzes?: any[]; lessons?: any[] };
    const createdChallenges: string[] = [];
    const createdQuizzes: string[] = [];
    for (const [i, c] of (body.challenges ?? []).entries()) {
      const doc = await ChallengeModel.create({
        courseId: course._id,
        teacherId: course.teacherId,
        title: c.title,
        description: c.description ?? '',
        section: c.section ?? 'Part 1',
        language: c.language,
        files: c.files,
        tests: c.tests,
        order: c.order ?? i,
        status: c.status ?? 'published',
      });
      createdChallenges.push(String(doc._id));
    }
    for (const q of (body.quizzes ?? [])) {
      const quiz = await QuizModel.create({
        courseId: course._id,
        teacherId: course.teacherId,
        title: q.title,
        description: q.description ?? '',
        section: q.section ?? 'Part 1',
        timeLimitSeconds: q.timeLimitSeconds ?? 300,
        allowMultipleAttempts: q.allowMultipleAttempts ?? false,
        status: q.status ?? 'published',
      });
      await QuestionModel.insertMany(q.questions.map((qq: any, idx: number) => ({
        quizId: quiz._id,
        text: qq.text,
        choices: qq.choices,
        correctIndex: qq.correctIndex,
        points: qq.points ?? 1,
        order: idx,
      })));
      createdQuizzes.push(String(quiz._id));
    }
    const createdLessons: string[] = [];
    for (const [i, l] of (body.lessons ?? []).entries()) {
      const doc = await LessonModel.create({
        courseId: course._id, teacherId: course.teacherId,
        title: l.title, content: l.content ?? '', section: l.section ?? 'Part 1',
        order: l.order ?? i, status: l.status ?? 'published',
      });
      createdLessons.push(String(doc._id));
    }
    res.status(201).json({ created: createdChallenges.length + createdQuizzes.length + createdLessons.length, challenges: createdChallenges, quizzes: createdQuizzes, lessons: createdLessons });
  } catch (err) { next(err); }
});

export const courseRoutes = router;
