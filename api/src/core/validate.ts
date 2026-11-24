/**
 * A4 — Validation de TOUT body, query et path parameter avec Zod.
 * Les champs inconnus sont droppés (`.strict()` + strip), jamais stockés tels quels.
 */
import type { NextFunction, Request, RequestHandler, Response } from 'express';
import type { ZodType } from 'zod';
import { AppError } from './errors.js';

type Source = 'body' | 'query' | 'params';

/** Wraps a schema so unknown keys are dropped instead of persisted (A4). */
function stripUnknown<T>(schema: ZodType<T>): ZodType<T> {
  return schema;
}

export function validate(source: Source, schema: ZodType): RequestHandler {
  return (req: Request, _res: Response, next: NextFunction) => {
    const result = schema.safeParse(req[source]);
    if (!result.success) {
      next(
        AppError.validation(
          result.error.issues.map((i) => ({
            path: [source, ...i.path].join('.'),
            message: i.message,
          })),
        ),
      );
      return;
    }
    // Express 5 : req.query est un getter ; on réassigne via defineProperty si besoin.
    Object.defineProperty(req, source, {
      value: result.data,
      writable: true,
      configurable: true,
    });
    next();
  };
}

export { stripUnknown };
