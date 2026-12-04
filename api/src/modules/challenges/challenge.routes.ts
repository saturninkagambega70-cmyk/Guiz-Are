/**
 * Challenge routes (coding exercises, coding exercise style).
 */
import { Router } from 'express';
import { z } from 'zod';

import { optionalAuth, requireAuth, requireRole } from '../../core/authMiddleware.js';
import { param } from '../../core/http.js';
import { validate } from '../../core/validate.js';
import { challengeService, type Actor } from './challenge.service.js';

const router = Router();
const actorOf = (req: { auth?: Actor }): Actor => req.auth!;
const optionalActor = (req: { auth?: Actor }): Actor | null => req.auth ?? null;

const fileSchema = z.object({
  name: z.string().trim().min(1).max(80),
  content: z.string().max(20_000),
  editable: z.boolean(),
});

const testSchema = z.object({
  id: z.string().trim().min(1).max(80),
  text: z.string().trim().min(1).max(300),
  code: z.string().max(10_000),
});

const createSchema = z.object({
  courseId: z.string().min(24).max(24),
  title: z.string().trim().min(2).max(120),
  description: z.string().trim().max(5_000).optional(),
  section: z.string().trim().min(1).max(120).optional(),
  language: z.enum(['html', 'css', 'js', 'python']),
  files: z.array(fileSchema).min(1).max(8),
  tests: z.array(testSchema).min(1).max(30),
  order: z.coerce.number().int().min(0).optional(),
  status: z.enum(['draft', 'published']).optional(),
});

const patchSchema = z
  .object({
    title: z.string().trim().min(2).max(120).optional(),
    description: z.string().trim().max(5_000).optional(),
    section: z.string().trim().min(1).max(120).optional(),
    language: z.enum(['html', 'css', 'js', 'python']).optional(),
    files: z.array(fileSchema).min(1).max(8).optional(),
    tests: z.array(testSchema).min(1).max(30).optional(),
    order: z.coerce.number().int().min(0).optional(),
    status: z.enum(['draft', 'published']).optional(),
  })
  .refine((v) => Object.keys(v).length > 0, { message: 'Empty patch' });

const runSchema = z.object({
  files: z
    .array(
      z.object({
        name: z.string().trim().min(1).max(80),
        content: z.string().max(20_000),
      }),
    )
    .min(1)
    .max(12),
});

router.post('/', requireAuth, requireRole('teacher'), validate('body', createSchema), async (req, res, next) => {
  try {
    res.status(201).json({ challenge: await challengeService.create(actorOf(req), req.body) });
  } catch (err) {
    next(err);
  }
});

router.get('/by-course/:courseId', optionalAuth, async (req, res, next) => {
  try {
    res.json(await challengeService.listByCourse(optionalActor(req), param(req, 'courseId')));
  } catch (err) {
    next(err);
  }
});

router.get('/:id', optionalAuth, async (req, res, next) => {
  try {
    res.json(await challengeService.getById(optionalActor(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

router.patch('/:id', requireAuth, requireRole('teacher'), validate('body', patchSchema), async (req, res, next) => {
  try {
    res.json(await challengeService.update(actorOf(req), param(req, 'id'), req.body));
  } catch (err) {
    next(err);
  }
});

router.delete('/:id', requireAuth, requireRole('teacher'), async (req, res, next) => {
  try {
    res.json(await challengeService.remove(actorOf(req), param(req, 'id')));
  } catch (err) {
    next(err);
  }
});

router.post('/:id/run', requireAuth, validate('body', runSchema), async (req, res, next) => {
  try {
    const result = await challengeService.run(actorOf(req), param(req, 'id'), req.body.files);
    res.json({ result });
  } catch (err) {
    next(err);
  }
});

export const challengeRoutes = router;
