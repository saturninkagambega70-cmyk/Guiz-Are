/**
 * A5 — Point de passage unique des erreurs.
 * Toutes les erreurs (AppError, Zod, Mongoose, inconnues) sortent dans le même format.
 */
import type { ErrorRequestHandler, RequestHandler } from 'express';
import { ZodError } from 'zod';
import { AppError } from './errors.js';

export const notFoundHandler: RequestHandler = (_req, _res, next) => {
  next(AppError.notFound('Route not found'));
};

export const errorHandler: ErrorRequestHandler = (err, _req, res, _next) => {
  if (err instanceof AppError) {
    res.status(err.status).json(err.toBody());
    return;
  }
  if (err instanceof ZodError) {
    const e = AppError.validation(err.issues);
    res.status(e.status).json(e.toBody());
    return;
  }
  // Mongoose : doublon d'index unique → 409
  if (typeof err === 'object' && err !== null && (err as { code?: number }).code === 11000) {
    const e = AppError.conflict('Duplicate value for a unique field');
    res.status(e.status).json(e.toBody());
    return;
  }
  // Express 4/5 body-parser : payload trop grand → 413
  if (
    typeof err === 'object' &&
    err !== null &&
    (err as { type?: string }).type === 'entity.too.large'
  ) {
    res.status(413).json({
      error: { code: 'VALIDATION_ERROR', message: 'Request body too large' },
    });
    return;
  }
  // Log interne (ne jamais leaker la stack au client)

  console.error('[unhandled]', err);
  const e = AppError.internal();
  res.status(e.status).json(e.toBody());
};
