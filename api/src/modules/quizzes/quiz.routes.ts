/**
 * Routes Quiz (A2). Les 3 règles serveur (R1/R2/R3) sont appliquées par quizService.
 * Le service ne renvoie JAMAIS le correctIndex avant soumission — la route ne fait que relayer.
 */
import { Router } from 'express';
import { z } from 'zod';
import { optionalAuth, requireAuth, requireRole } from '../../core/authMiddleware.js';
import { validate } from '../../core/validate.js';
import { param } from '../../core/http.js';
import { quizService, type Actor } from './quiz.service.js';

const router = Router();
export const attemptRouter = Router();
const actorOf = (req: { auth?: Actor }): Actor => req.auth!;
const optionalActor = (req: { auth?: Actor }): Actor | null => req.auth ?? null;

const paginationQuery = z.object({
  page: z.coerce.number().int().min(1).optional(),
  pageSize: z.coerce.number().int().min(1).max(50).optional(),
});

const createQuizSchema = z.object({
  courseId: z.string().min(24).max(24),
  title: z.string().trim().min(2).max(120),
  description: z.string().trim().max(1000).optional(),
  section: z.string().trim().min(1).max(120).optional(),
  timeLimitSeconds: z.coerce.number().int().min(10).max(7200),
  allowMultipleAttempts: z.boolean().optional(),
  opensAt: z.string().datetime().nullable().optional(),
  closesAt: z.string().datetime().nullable().optional(),
});

const patchQuizSchema = z
  .object({
    title: z.string().trim().min(2).max(120).optional(),
    description: z.string().trim().max(1000).optional(),
    section: z.string().trim().min(1).max(120).optional(),
    timeLimitSeconds: z.coerce.number().int().min(10).max(7200).optional(),
    allowMultipleAttempts: z.boolean().optional(),
    status: z.enum(['draft', 'published', 'closed']).optional(),
    opensAt: z.string().datetime().nullable().optional(),
    closesAt: z.string().datetime().nullable().optional(),
  })
  .refine((v) => Object.keys(v).length > 0, { message: 'Empty patch' });

const questionSchema = z.object({
  text: z.string().trim().min(1).max(500),
  choices: z.array(z.string().trim().min(1).max(200)).min(2).max(6),
  correctIndex: z.coerce.number().int().min(0).max(5),
  points: z.coerce.number().int().min(1).max(100).optional(),
});

const submitSchema = z.object({
  answers: z
    .array(
      z.object({
        questionId: z.string().min(24).max(24),
        selectedIndex: z.coerce.number().int().min(0).max(10),
      }),
    )
    .max(200),
});

// ------------------------------------------------------- TEACHER

router.post(
  '/',
  requireAuth,
  requireRole('teacher'),
  validate('body', createQuizSchema),
  async (req, res, next) => {
    try {
      res.status(201).json({ quiz: await quizService.create(actorOf(req), req.body) });
    } catch (err) {
      next(err);
    }
  },
);

router.get('/by-course/:courseId', optionalAuth, validate('query', paginationQuery), async (req, res, next) => {
  try {
    const actor = optionalActor(req);
    const result =
      actor?.role === 'teacher'
        ? await quizService.listForTeacher(actor, param(req, 'courseId'), req.query)
        : await quizService.listForStudent(actor, param(req, 'courseId'), req.query);
    res.json(result);
  } catch (err) {
    next(err);
  }
});

router.patch(
  '/:id',
  requireAuth,
  requireRole('teacher'),
  validate('body', patchQuizSchema),
  async (req, res, next) => {
    try {
      res.json({ quiz: await quizService.updateQuiz(actorOf(req), param(req, 'id'), req.body) });
    } catch (err) {
      next(err);
    }
  },
);

router.delete('/:id', requireAuth, requireRole('teacher'), async (req, res, next) => {
  try {
    res.json(await quizService.deleteQuiz(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

// Questions — le TEACHER voit les correctIndex, l'élève jamais (R1).
router.post(
  '/:id/questions',
  requireAuth,
  requireRole('teacher'),
  validate('body', questionSchema),
  async (req, res, next) => {
    try {
      res.status(201).json({
        question: await quizService.addQuestion(actorOf(req), param(req, 'id'), req.body),
      });
    } catch (err) {
      next(err);
    }
  },
);

router.get('/:id/questions', requireAuth, requireRole('teacher'), async (req, res, next) => {
  try {
    res.json(await quizService.listQuestionsForTeacher(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

router.delete('/:id/questions/:questionId', requireAuth, requireRole('teacher'), async (req, res, next) => {
  try {
    res.json(
      await quizService.removeQuestion(actorOf(req), param(req, 'id'), param(req, 'questionId')),
    );
  } catch (err) {
    next(err);
  }
});

// ------------------------------------------------------- TENTATIVES (C3, R2, R3)

router.post('/:id/attempts', requireAuth, requireRole('student'), async (req, res, next) => {
  try {
    res.status(201).json(await quizService.startAttempt(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

// C6 — leaderboard (étudiant membre du cours ou teacher propriétaire)
router.get('/:id/leaderboard', requireAuth, async (req, res, next) => {
  try {
    res.json(await quizService.leaderboard(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

// C5 — statistiques par question (teacher)
router.get('/:id/stats', requireAuth, requireRole('teacher'), async (req, res, next) => {
  try {
    res.json(await quizService.questionStats(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

export const quizRoutes = router;

// ------------------------------------------------------- ATTEMPTS (monté sur /attempts)

attemptRouter.use(requireAuth);

attemptRouter.get('/:id', async (req, res, next) => {
  try {
    res.json(await quizService.getAttempt(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

// R2 + C4 : la soumission est notée par le serveur, à l'heure serveur.
attemptRouter.post('/:id/submit', validate('body', submitSchema), async (req, res, next) => {
  try {
    res.json(await quizService.submitAttempt(actorOf(req), param(req, 'id'), req.body));
  } catch (err) {
    next(err);
  }
});

attemptRouter.get('/:id/results', async (req, res, next) => {
  try {
    res.json(await quizService.getResults(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

attemptRouter.get(
  '/',
  validate('query', paginationQuery.extend({ quizId: z.string().optional() })),
  async (req, res, next) => {
    try {
      res.json(await quizService.myAttempts(actorOf(req), req.query));
    } catch (err) {
      next(err);
    }
  },
);
