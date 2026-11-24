/**
 * A5 — Un seul format d'erreur pour toute l'API.
 *
 * Toute réponse d'erreur du serveur a la forme :
 *   { "error": { "code": "VALIDATION_ERROR", "message": "...", "details": [...] } }
 */

export type ErrorCode =
  | 'VALIDATION_ERROR' // 422 — schéma Zod invalide (F10 s'attend à du 422)
  | 'UNAUTHORIZED' // 401 — pas de token / token invalide
  | 'TOKEN_EXPIRED' // 401 — access token expiré (l'app doit refresh)
  | 'FORBIDDEN' // 403 — autorisation objet/ rôle refusée (A7)
  | 'NOT_FOUND' // 404 — ressource inexistante ou non visible par ce user
  | 'CONFLICT' // 409 — doublon (ex: deja joinné, tentative deja existante)
  | 'GONE' // 410 — tentative expirée / quiz clos
  | 'RATE_LIMITED' // 429
  | 'INTERNAL'; // 500

export interface ApiErrorBody {
  error: {
    code: ErrorCode;
    message: string;
    details?: unknown;
  };
}

export class AppError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: ErrorCode,
    message: string,
    public readonly details?: unknown,
  ) {
    super(message);
    this.name = 'AppError';
  }

  toBody(): ApiErrorBody {
    const error: ApiErrorBody['error'] = { code: this.code, message: this.message };
    if (this.details !== undefined) error.details = this.details;
    return { error };
  }

  static validation(details: unknown, message = 'Validation failed') {
    return new AppError(422, 'VALIDATION_ERROR', message, details);
  }
  static unauthorized(message = 'Authentication required') {
    return new AppError(401, 'UNAUTHORIZED', message);
  }
  static tokenExpired(message = 'Access token expired') {
    return new AppError(401, 'TOKEN_EXPIRED', message);
  }
  static forbidden(message = 'You are not allowed to access this resource') {
    return new AppError(403, 'FORBIDDEN', message);
  }
  static notFound(message = 'Resource not found') {
    return new AppError(404, 'NOT_FOUND', message);
  }
  static conflict(message = 'Resource already exists') {
    return new AppError(409, 'CONFLICT', message);
  }
  static gone(message = 'Resource is no longer available') {
    return new AppError(410, 'GONE', message);
  }
  static internal(message = 'Internal server error') {
    return new AppError(500, 'INTERNAL', message);
  }
}
