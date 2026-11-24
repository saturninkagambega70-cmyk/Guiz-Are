/**
 * Routes d'authentification (A2 : routes séparées des controllers/services).
 * POST /auth/register  POST /auth/login  POST /auth/refresh  POST /auth/logout  GET /auth/me
 */
import { Router } from 'express';
import { z } from 'zod';
import { env } from '../../config/env.js';
import { requireAuth } from '../../core/authMiddleware.js';
import { AppError } from '../../core/errors.js';
import { validate } from '../../core/validate.js';
import { UserModel } from '../users/user.model.js';
import { authService } from './auth.service.js';

const router = Router();

// A11 — rate limiting strict sur l'authentification (monté dans app.ts aussi, ici en supplément
// pour les endpoints les plus sensibles : login/register).
const registerSchema = z.object({
  email: z.string().email().max(254),
  // Argon2id recommande ≥ 8 ; on exige 10+ pour un produit scolaire exposé.
  password: z.string().min(10, 'Password must be at least 10 characters').max(128),
  displayName: z.string().trim().min(2).max(80),
  role: z.enum(['teacher', 'student']),
});

const loginSchema = z.object({
  email: z.string().email().max(254),
  password: z.string().min(1).max(128),
});

function publicUser(u: {
  _id: unknown;
  email: string;
  displayName: string;
  role: string;
  courseIds?: unknown[];
}) {
  return {
    id: String(u._id),
    email: u.email,
    displayName: u.displayName,
    role: u.role,
    courseIds: u.courseIds ?? [],
  };
}

router.post('/register', validate('body', registerSchema), async (req, res, next) => {
  try {
    const result = await authService.register(req.body);
    res.cookie(authService.REFRESH_COOKIE, result.refreshToken, result.refreshCookieOptions);
    res.status(201).json({
      user: publicUser(result.user),
      accessToken: result.accessToken,
    });
  } catch (err) {
    next(err);
  }
});

router.post('/login', validate('body', loginSchema), async (req, res, next) => {
  try {
    const result = await authService.login(req.body);
    res.cookie(authService.REFRESH_COOKIE, result.refreshToken, result.refreshCookieOptions);
    res.json({ user: publicUser(result.user), accessToken: result.accessToken });
  } catch (err) {
    next(err);
  }
});

/** Rotation du refresh token (cookie httpOnly, non relisible par l'app). */
router.post('/refresh', async (req, res, next) => {
  try {
    const raw = req.cookies?.[authService.REFRESH_COOKIE] as string | undefined;
    if (!raw) throw AppError.unauthorized('No refresh token');
    const result = await authService.refresh(raw);
    res.cookie(authService.REFRESH_COOKIE, result.refreshToken, result.refreshCookieOptions);
    res.json({ user: publicUser(result.user), accessToken: result.accessToken });
  } catch (err) {
    next(err);
  }
});

router.post('/logout', async (req, res, next) => {
  try {
    const raw = req.cookies?.[authService.REFRESH_COOKIE] as string | undefined;
    await authService.logout(raw);
    res.clearCookie(authService.REFRESH_COOKIE, { path: '/auth' });
    res.status(204).end();
  } catch (err) {
    next(err);
  }
});

router.get('/me', requireAuth, async (req, res, next) => {
  try {
    const user = await UserModel.findById(req.auth!.userId);
    if (!user) throw AppError.notFound('Account no longer exists');
    res.json({ user: publicUser(user) });
  } catch (err) {
    next(err);
  }
});

export const authRoutes = router;
export { publicUser, env as authEnv };
