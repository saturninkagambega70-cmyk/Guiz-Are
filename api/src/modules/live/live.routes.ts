/**
 * Routes HTTP Live (AD1) — POST /quizzes/:id/live/start|end + GET /live/state.
 *
 * Attention : 'live' est un nouveau statut QuizStatus. La table des routes
 * est tracée dans README.md (A13).
 */
import { Router } from 'express';

import { requireRole } from '../../core/authMiddleware.js';
import { param } from '../../core/http.js';
import type { Actor } from '../quizzes/quiz.service.js';
import { liveService } from './live.service.js';

const actorOf = (req: { auth?: Actor }): Actor => req.auth!;

export const liveRoutes = Router();

/** POST /quizzes/:quizId/live/start — Teacher démarre le live. */
liveRoutes.post('/quizzes/:quizId/live/start', requireRole('teacher'), async (req, res, next) => {
  try {
    const state = await liveService.start(actorOf(req), param(req, 'quizId'));
    res.status(201).json(state);
  } catch (err) {
    next(err);
  }
});

/** POST /quizzes/:quizId/live/end — Teacher arrête le live. */
liveRoutes.post('/quizzes/:quizId/live/end', requireRole('teacher'), async (req, res, next) => {
  try {
    await liveService.end(actorOf(req), param(req, 'quizId'));
    res.json({ ok: true });
  } catch (err) {
    next(err);
  }
});

/** GET /quizzes/:quizId/live/state — état courant (students + teacher). */
liveRoutes.get('/quizzes/:quizId/live/state', async (req, res, next) => {
  try {
    res.json(await liveService.state(actorOf(req), param(req, 'quizId')));
  } catch (err) {
    next(err);
  }
});

export default liveRoutes;
