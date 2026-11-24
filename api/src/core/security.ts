/**
 * A6 — Authentification :
 * - Access token  : JWT signé, TTL court (15 m), en-tête Authorization.
 * - Refresh token : valeur opaque aléatoire dans un cookie httpOnly, stockée HASHÉE en base
 *                   avec une famille (rotation) et un flag révocation.
 * - Rotation one-time use : à chaque /auth/refresh l'ancien est révoqué ; si un refresh déjà
 *                   consommé est rejoué (vol), toute la famille est révoquée.
 *
 * Choix d'implémentation (à connaître pour la soutenance) :
 * - Mots de passe  → Argon2id ( lent, salé, anti crack GPU ).
 * - Refresh tokens → HMAC-SHA256 déterministe : il faut retrouver le token en base par son hash ;
 *                    un hash salé (Argon2/bcrypt) donnerait un résultat différent à chaque appel
 *                    et rendrait la recherche impossible. Le HMAC lie aussi le hash au secret serveur.
 */
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { hash, verify } from '@node-rs/argon2';
import jwt from 'jsonwebtoken';
import { env } from '../config/env.js';

export type Role = 'teacher' | 'student';

export interface AccessTokenPayload {
  sub: string; // user id
  role: Role;
  tokenId: string; // famille du refresh token, pour la révocation fine
}

/** Hash déterministe d'un refresh token (stockage en base). */
export function hashToken(token: string): string {
  return createHmac('sha256', env.REFRESH_TOKEN_SECRET).update(token).digest('hex');
}

/** Vérifie un reçu contre le hash stocké, en temps constant. */
export function verifyTokenHash(storedHash: string, token: string): boolean {
  const a = Buffer.from(storedHash, 'hex');
  const b = Buffer.from(hashToken(token), 'hex');
  return a.length === b.length && timingSafeEqual(a, b);
}

/** Argon2id — réservé aux mots de passe. */
export const hashPassword = (password: string): Promise<string> => hash(password);
export const verifyPassword = (stored: string, password: string): Promise<boolean> =>
  verify(stored, password).catch(() => false);

/** TTL explicite : JWT accepte "15m", "30d" (StringValue) ou un nombre de secondes. */
type ExpiresIn = NonNullable<jwt.SignOptions['expiresIn']>;

export function signAccessToken(payload: AccessTokenPayload): string {
  return jwt.sign(payload, env.ACCESS_TOKEN_SECRET, {
    expiresIn: env.ACCESS_TOKEN_TTL as ExpiresIn,
  });
}

export function verifyAccessToken(token: string): AccessTokenPayload {
  return jwt.verify(token, env.ACCESS_TOKEN_SECRET) as AccessTokenPayload;
}

/** Le refresh est une valeur opaque que seul le serveur peut lire (stockée hashée). */
export function newRefreshToken(): { token: string; family: string } {
  const token = randomBytes(48).toString('base64url');
  return { token, family: randomBytes(12).toString('base64url') };
}

export function newFamilyId(): string {
  return randomBytes(12).toString('base64url');
}
