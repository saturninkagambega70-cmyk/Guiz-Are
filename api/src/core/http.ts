/**
 * Lecture typée des paramètres de route.
 * @types/express type `req.params` en `string | string[]` (wildcards Express) : ce helper
 * centralise le rétrécissement au lieu de disperser des casts `as string` dans les routes.
 */
import type { Request } from 'express';

export function param(req: Request, name: string): string {
  const value = req.params[name];
  if (Array.isArray(value)) return value[0] ?? '';
  return value ?? '';
}
