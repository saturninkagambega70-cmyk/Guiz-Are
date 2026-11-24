/**
 * Routes Course (A2). Toutes les routes protégées passent par requireAuth (A7).
 * Table d'endpoints documentée dans README.md + requests.http (A13).
 */
import { Router } from 'express';
import { z } from 'zod';
import { requireAuth, requireRole } from '../../core/authMiddleware.js';
import { validate } from '../../core/validate.js';
import { param } from '../../core/http.js';
import { courseService, type Actor } from './course.service.js';

const router = Router();
router.use(requireAuth);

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
router.post('/', requireRole('teacher'), validate('body', createSchema), async (req, res, next) => {
  try {
    const course = await courseService.create(actorOf(req), req.body);
    res.status(201).json({ course });
  } catch (err) {
    next(err);
  }
});

// GET /courses — mes cours, paginés, avec recherche (A9)
router.get('/', validate('query', paginationQuery), async (req, res, next) => {
  try {
    res.json(await courseService.listMine(actorOf(req), req.query));
  } catch (err) {
    next(err);
  }
});

// POST /courses/join — C2 : rejoindre par code
router.post(
  '/join',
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
router.get('/:id', async (req, res, next) => {
  try {
    res.json({ course: await courseService.getById(actorOf(req), param(req, 'id')) });
  } catch (err) {
    next(err);
  }
});

// GET /courses/:id/students — membres (A7)
router.get('/:id/students', async (req, res, next) => {
  try {
    res.json(await courseService.listStudents(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

// POST /courses/:id/leave — le membre se retire, ou le teacher peut aussi
router.post('/:id/leave', async (req, res, next) => {
  try {
    res.json(await courseService.leave(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

export const courseRoutes = router;
