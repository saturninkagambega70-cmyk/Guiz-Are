/**
 * A7 — Middlewares d'authentification et d'autorisation.
 * - requireAuth  : valide l'access token, injecte l'utilisateur dans req.auth
 * - requireRole  : vérification de rôle (teacher / student)
 * - requireSelfOrRole : autorisation objet de base (le propriétaire ou un rôle privilégié)
 */
import type { NextFunction, Request, RequestHandler, Response } from 'express';
import { AppError } from './errors.js';
import { verifyAccessToken, type Role } from './security.js';

export interface AuthContext {
  userId: string;
  role: Role;
  tokenId: string;
}

declare module 'express-serve-static-core' {
  interface Request {
    auth?: AuthContext;
  }
}

export const requireAuth: RequestHandler = (req: Request, _res: Response, next: NextFunction) => {
  const header = req.headers.authorization;
  if (!header?.startsWith('Bearer ')) {
    next(AppError.unauthorized());
    return;
  }
  try {
    const payload = verifyAccessToken(header.slice(7));
    req.auth = { userId: payload.sub, role: payload.role, tokenId: payload.tokenId };
    next();
  } catch (err) {
    if (err instanceof Error && err.name === 'TokenExpiredError') {
      next(AppError.tokenExpired());
      return;
    }
    next(AppError.unauthorized('Invalid access token'));
  }
};

export const requireRole =
  (...roles: Role[]): RequestHandler =>
  (req, _res, next) => {
    if (!req.auth) {
      next(AppError.unauthorized());
      return;
    }
    if (!roles.includes(req.auth.role)) {
      next(AppError.forbidden(`Requires role: ${roles.join(' or ')}`));
      return;
    }
    next();
  };

/** Optionnel : peuple req.auth si un token valide est fourni, sans bloquer. */
export const optionalAuth: RequestHandler = (req, _res, next) => {
  const header = req.headers.authorization;
  if (!header?.startsWith('Bearer ')) {
    next();
    return;
  }
  try {
    const payload = verifyAccessToken(header.slice(7));
    req.auth = { userId: payload.sub, role: payload.role, tokenId: payload.tokenId };
  } catch {
    // token absent/expiré → on reste anonyme
  }
  next();
};
