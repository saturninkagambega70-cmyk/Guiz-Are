/**
 * A6 — Service d'authentification : register, login, refresh (rotation), logout (révocation).
 * Le refresh n'est JAMAIS traité comme un secret devinable : le serveur ne connaît que son hash.
 */

import { env } from '../../config/env.js';
import { AppError } from '../../core/errors.js';
import {
  hashPassword,
  hashToken,
  verifyPassword,
  newFamilyId,
  newRefreshToken,
  signAccessToken,
  type Role,
} from '../../core/security.js';
import { SessionModel } from './session.model.js';
import { UserModel, type UserDoc } from '../users/user.model.js';

const REFRESH_COOKIE = 'qa_refresh';

function ttlToMs(ttl: string): number {
  const m = /^(\d+)([smhd])$/.exec(ttl);
  if (!m) return 30 * 24 * 60 * 60 * 1000;
  const n = Number(m[1]);
  const unit = { s: 1_000, m: 60_000, h: 3_600_000, d: 86_400_000 }[m[2] as 's' | 'm' | 'h' | 'd'];
  return n * unit;
}

export interface AuthResult {
  user: UserDoc;
  accessToken: string;
  refreshToken: string;
  refreshCookieOptions: {
    httpOnly: true;
    secure: boolean;
    sameSite: 'lax' | 'strict' | 'none';
    path: string;
    maxAge: number;
  };
}

function refreshCookieOptions(): AuthResult['refreshCookieOptions'] {
  return {
    httpOnly: true,
    secure: env.COOKIE_SECURE,
    sameSite: 'lax',
    path: '/auth',
    maxAge: ttlToMs(env.REFRESH_TOKEN_TTL),
  };
}

/** Émet une session de refresh (valeur opaque aléatoire, stockée hashée, avec famille). */
async function issueSession(userId: string, family: string): Promise<string> {
  const { token } = newRefreshToken();
  await SessionModel.create({
    userId,
    tokenHash: hashToken(token),
    family,
    expiresAt: new Date(Date.now() + ttlToMs(env.REFRESH_TOKEN_TTL)),
  });
  return token;
}

export const authService = {
  REFRESH_COOKIE,

  async register(input: {
    email: string;
    password: string;
    displayName: string;
    role: Role;
  }): Promise<AuthResult> {
    const existing = await UserModel.findOne({ email: input.email });
    if (existing) throw AppError.conflict('An account with this email already exists');

    const user = await UserModel.create({
      email: input.email,
      displayName: input.displayName,
      role: input.role,
      passwordHash: await hashPassword(input.password),
    });

    return buildResult(user);
  },

  async login(input: { email: string; password: string }): Promise<AuthResult> {
    const user = await UserModel.findOne({ email: input.email }).select('+passwordHash');
    if (!user) throw AppError.unauthorized('Invalid email or password');

    const ok = await verifyPassword(user.passwordHash, input.password);
    if (!ok) throw AppError.unauthorized('Invalid email or password');

    return buildResult(user);
  },

  /**
   * Refresh avec ROTATION one-time use — l'ORDRE des vérifications est un choix de sécurité :
   * 1. déjà consommé (usedAt) → VOL : toute la famille est révoquée → 401
   *    (AVANT la vérification de revokedAt : un token rejoué porte aussi revokedAt, et une
   *    vérification "révoqué" en premier masquerait le vol et laisserait la famille active)
   * 2. révoqué / expiré / inconnu → 401
   * 3. sinon : l'ancien est révoqué, un nouveau est émis dans la même famille
   */
  async refresh(rawToken: string): Promise<AuthResult> {
    const session = await SessionModel.findOne({ tokenHash: hashToken(rawToken) });
    if (!session || session.expiresAt < new Date()) {
      throw AppError.unauthorized('Invalid refresh token');
    }
    if (session.usedAt) {
      await SessionModel.updateMany(
        { family: session.family, revokedAt: null },
        { revokedAt: new Date() },
      );
      throw AppError.unauthorized('Refresh token reuse detected — session family revoked');
    }
    if (session.revokedAt) {
      throw AppError.unauthorized('Invalid refresh token');
    }

    const user = await UserModel.findById(session.userId);
    if (!user) throw AppError.unauthorized('Account no longer exists');

    const newToken = await issueSession(String(user._id), session.family);
    await SessionModel.updateOne(
      { _id: session._id },
      { revokedAt: new Date(), usedAt: new Date(), replacedByHash: hashToken(newToken) },
    );

    return {
      user,
      accessToken: signAccessToken({
        sub: String(user._id),
        role: user.role,
        tokenId: session.family,
      }),
      refreshToken: newToken,
      refreshCookieOptions: refreshCookieOptions(),
    };
  },

  /** Logout (A6) : révoque la session courante. */
  async logout(rawToken: string | undefined): Promise<void> {
    if (!rawToken) return;
    await SessionModel.updateOne(
      { tokenHash: hashToken(rawToken), revokedAt: null },
      { revokedAt: new Date() },
    );
  },
};

/** Émet access + refresh pour un utilisateur (famille de session dédiée). */
async function buildResult(user: UserDoc): Promise<AuthResult> {
  const family = newFamilyId();
  const refreshToken = await issueSession(String(user._id), family);
  return {
    user,
    accessToken: signAccessToken({ sub: String(user._id), role: user.role, tokenId: family }),
    refreshToken,
    refreshCookieOptions: refreshCookieOptions(),
  };
}
