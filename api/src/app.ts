/**
 * Assemblage de l'Express app (A2, A11) — testable sans écouter de port.
 * Les limites de rate limiting sont injectables pour que les tests puissent en exercer une basse.
 */
import cookieParser from 'cookie-parser';
import cors from 'cors';
import express, { type Express } from 'express';
import rateLimit from 'express-rate-limit';
import helmet from 'helmet';
import { pinoHttp } from 'pino-http';
import { env } from './config/env.js';
import { errorHandler, notFoundHandler } from './core/errorHandler.js';
import { authRoutes } from './modules/auth/auth.routes.js';
import { certificateRoutes } from './modules/certificates/certificate.routes.js';
import { challengeRoutes } from './modules/challenges/challenge.routes.js';
import { lessonRoutes } from './modules/lessons/lesson.routes.js';
import { courseRoutes } from './modules/courses/course.routes.js';
import { attemptRouter, quizRoutes } from './modules/quizzes/quiz.routes.js';
import { liveRoutes } from './modules/live/live.routes.js';

export interface AppConfig {
  /** Override de la limite d'appels auth par fenêtre (utilisé par les tests). */
  authRateLimitMax?: number;
}

export function createApp(config: AppConfig = {}): Express {
  const app = express();

  // A11 — sécurité de base.
  app.use(helmet());
  app.use(
    cors({
      origin: env.CORS_ORIGINS.split(',').map((o) => o.trim()),
      credentials: true,
    }),
  );

  app.use(pinoHttp({ level: env.NODE_ENV === 'test' ? 'silent' : 'info' }));

  // A11 — limite de taille de body.
  app.use(express.json({ limit: env.BODY_LIMIT }));

  // A11 — rate limiting global + fenêtre stricte sur l'auth (montée sur /auth).
  const globalLimiter = rateLimit({
    windowMs: env.RATE_LIMIT_WINDOW_MS,
    max: env.RATE_LIMIT_MAX,
    standardHeaders: true,
    legacyHeaders: false,
    message: { error: { code: 'RATE_LIMITED', message: 'Too many requests' } },
  });
  const authLimiter = rateLimit({
    windowMs: env.RATE_LIMIT_WINDOW_MS,
    max: config.authRateLimitMax ?? env.AUTH_RATE_LIMIT_MAX,
    standardHeaders: true,
    legacyHeaders: false,
    message: { error: { code: 'RATE_LIMITED', message: 'Too many attempts, try again later' } },
  });

  app.use(globalLimiter);
  app.use(cookieParser());

  app.get('/health', (_req, res) => {
    res.json({ status: 'ok', service: 'quizarena-api', uptime: process.uptime() });
  });

  app.use('/auth', authLimiter, authRoutes);

  // Ressources métier — toutes protégées par requireAuth monté dans chaque routeur.
  app.use('/courses', courseRoutes);
  app.use('/certificates', certificateRoutes);
  app.use('/challenges', challengeRoutes);
  app.use('/lessons', lessonRoutes);
  app.use('/quizzes', quizRoutes);
  app.use('/attempts', attemptRouter);
  // AD1 — Live quiz (temps réel via WebSocket)
  app.use(liveRoutes);

  app.use(notFoundHandler);
  app.use(errorHandler);

  return app;
}
