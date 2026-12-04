import { Router } from 'express';
import { z } from 'zod';
import { optionalAuth, requireAuth, requireRole } from '../../core/authMiddleware.js';
import { param } from '../../core/http.js';
import { validate } from '../../core/validate.js';
import { lessonService, type Actor } from './lesson.service.js';

const router = Router();
const actorOf = (req: { auth?: Actor }): Actor => req.auth!;
const optionalActor = (req: { auth?: Actor }): Actor | null => req.auth ?? null;

const createSchema = z.object({
  courseId: z.string().min(24).max(24),
  title: z.string().trim().min(2).max(120),
  content: z.string().max(20000).optional(),
  section: z.string().trim().min(1).max(120).optional(),
  order: z.coerce.number().int().min(0).optional(),
  status: z.enum(['draft', 'published']).optional(),
});

router.post('/', requireAuth, requireRole('teacher'), validate('body', createSchema), async (req, res, next) => {
  try { res.status(201).json({ lesson: await lessonService.create(actorOf(req), req.body) }); } catch (e) { next(e); }
});
router.get('/by-course/:courseId', optionalAuth, async (req, res, next) => {
  try { res.json(await lessonService.listByCourse(optionalActor(req), param(req, 'courseId'))); } catch (e) { next(e); }
});
router.get('/:id', optionalAuth, async (req, res, next) => {
  try { res.json(await lessonService.getById(optionalActor(req), param(req, 'id'))); } catch (e) { next(e); }
});
router.post('/:id/complete', requireAuth, requireRole('student'), async (req, res, next) => {
  try { res.json(await lessonService.complete(actorOf(req), param(req, 'id'))); } catch (e) { next(e); }
});
router.delete('/:id', requireAuth, requireRole('teacher'), async (req, res, next) => {
  try { res.json(await lessonService.remove(actorOf(req), param(req, 'id'))); } catch (e) { next(e); }
});

export const lessonRoutes = router;
