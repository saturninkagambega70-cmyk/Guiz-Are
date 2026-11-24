/**
 * A12 — Tests d'intégration : authentification complète (register → login → refresh → logout),
 * révocation, format d'erreur unique, validation, rate limit, et base du "B ne touche pas A".
 */
import { beforeEach, describe, expect, it } from 'vitest';
import request from 'supertest';
import { createApp } from '../src/app.js';
import { SessionModel } from '../src/modules/auth/session.model.js';
import { UserModel } from '../src/modules/users/user.model.js';

/** App de test standard : limite haute pour ne pas interférer entre les cas. */
const app = createApp({ authRateLimitMax: 100_000 });
/** App dédiée au test A11 : limite basse volontaire. */
const floodApp = createApp({ authRateLimitMax: 5 });

beforeEach(async () => {
  await Promise.all([UserModel.deleteMany({}), SessionModel.deleteMany({})]);
});

describe('POST /auth/register', () => {
  it('creates a student and returns 201 with an access token (no password leak)', async () => {
    const res = await request(app).post('/auth/register').send({
      email: 'ANA@Example.com',
      password: 'super-secret-1',
      displayName: 'Ana Student',
      role: 'student',
    });

    expect(res.status).toBe(201);
    expect(res.body.accessToken).toBeTruthy();
    expect(res.body.user).toMatchObject({ email: 'ana@example.com', role: 'student' });
    expect(JSON.stringify(res.body)).not.toContain('password');
    expect(JSON.stringify(res.body)).not.toContain('passwordHash');

    // A6 — le hash Argon2id est bien en base, jamais en clair.
    const inDb = await UserModel.findOne({ email: 'ana@example.com' }).select('+passwordHash');
    expect(inDb).toBeTruthy();
    expect(inDb!.passwordHash).not.toContain('super-secret-1');
    expect(inDb!.passwordHash.startsWith('$argon2')).toBe(true);
  });

  it('rejects a duplicate email with 409 CONFLICT (single error format)', async () => {
    await request(app).post('/auth/register').send({
      email: 'dup@mail.com',
      password: 'super-secret-1',
      displayName: 'Ana',
      role: 'student',
    });
    const res = await request(app).post('/auth/register').send({
      email: 'dup@mail.com',
      password: 'super-secret-1',
      displayName: 'Ben',
      role: 'student',
    });

    expect(res.status).toBe(409);
    expect(res.body).toEqual({ error: { code: 'CONFLICT', message: expect.any(String) } });
  });

  it('rejects invalid payloads with 422 VALIDATION_ERROR and field details (A4/F10)', async () => {
    const res = await request(app)
      .post('/auth/register')
      .send({ email: 'not-an-email', password: 'short', role: 'wizard' });

    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
    expect(Array.isArray(res.body.error.details)).toBe(true);
    expect(res.body.error.details.length).toBeGreaterThan(0);
  });

  it('drops unknown fields instead of persisting them (A4)', async () => {
    const res = await request(app).post('/auth/register').send({
      email: 'clean@mail.com',
      password: 'super-secret-1',
      displayName: 'Clean',
      role: 'student',
      isAdmin: true, // field not in schema → dropped, not persisted
    });
    expect(res.status).toBe(201);
    const inDb = await UserModel.findOne({ email: 'clean@mail.com' });
    expect(inDb).toBeTruthy();
    expect((inDb!.toObject() as unknown as Record<string, unknown>).isAdmin).toBeUndefined();
    expect(res.body.user.isAdmin).toBeUndefined();
  });

  it('requires a password of at least 10 characters', async () => {
    const res = await request(app)
      .post('/auth/register')
      .send({ email: 'weak@mail.com', password: 'short', displayName: 'Weak', role: 'student' });
    expect(res.status).toBe(422);
  });
});

describe('POST /auth/login', () => {
  it('logs in with correct credentials and rejects wrong ones with 401 (no user enumeration)', async () => {
    await request(app).post('/auth/register').send({
      email: 'login@mail.com',
      password: 'super-secret-1',
      displayName: 'Leo',
      role: 'teacher',
    });

    const ok = await request(app)
      .post('/auth/login')
      .send({ email: 'login@mail.com', password: 'super-secret-1' });
    expect(ok.status).toBe(200);
    expect(ok.body.accessToken).toBeTruthy();

    const wrongPass = await request(app)
      .post('/auth/login')
      .send({ email: 'login@mail.com', password: 'wrong-password-1' });
    const wrongUser = await request(app)
      .post('/auth/login')
      .send({ email: 'nobody@mail.com', password: 'super-secret-1' });

    expect(wrongPass.status).toBe(401);
    expect(wrongUser.status).toBe(401);
    // Même message = pas d'énumération d'utilisateurs.
    expect(wrongPass.body.error.message).toBe(wrongUser.body.error.message);
  });
});

describe('POST /auth/refresh — rotation (A6)', () => {
  async function registerAndGetCookie() {
    const res = await request(app).post('/auth/register').send({
      email: 'rot@mail.com',
      password: 'super-secret-1',
      displayName: 'Rita',
      role: 'student',
    });
    const cookie = res.headers['set-cookie'] as unknown as string[];
    return { cookie: cookie.join('; '), accessToken: res.body.accessToken as string };
  }

  it('issues a new access token from a valid refresh cookie', async () => {
    const { cookie } = await registerAndGetCookie();
    const res = await request(app).post('/auth/refresh').set('Cookie', cookie);

    expect(res.status).toBe(200);
    expect(res.body.accessToken).toBeTruthy();
    expect(res.headers['set-cookie']?.[0] ?? res.headers['set-cookie']).toContain('qa_refresh=');
  });

  it('refresh token is one-time use: replay revokes the whole family (A6 anti-theft)', async () => {
    const { cookie } = await registerAndGetCookie();

    // 1er usage : OK
    const first = await request(app).post('/auth/refresh').set('Cookie', cookie);
    expect(first.status).toBe(200);

    // Rejeu du MÊME token (volé) : toute la famille est révoquée.
    const replay = await request(app).post('/auth/refresh').set('Cookie', cookie);
    expect(replay.status).toBe(401);

    // Le token émis au 1er refresh est lui aussi révoqué (même famille).
    const newCookie = (first.headers['set-cookie'] as unknown as string[]) ?? [];
    const after = await request(app)
      .post('/auth/refresh')
      .set('Cookie', newCookie.map(String).join('; '));
    expect(after.status).toBe(401);
  });

  it('rejects a missing refresh cookie with 401', async () => {
    const res = await request(app).post('/auth/refresh');
    expect(res.status).toBe(401);
    expect(res.body.error.code).toBe('UNAUTHORIZED');
  });
});

describe('POST /auth/logout — révocation (A6)', () => {
  it('revokes the session: the refresh cookie no longer works', async () => {
    const reg = await request(app).post('/auth/register').send({
      email: 'out@mail.com',
      password: 'super-secret-1',
      displayName: 'Oli',
      role: 'student',
    });
    const cookie = (reg.headers['set-cookie'] as unknown as string[]).join('; ');

    const out = await request(app).post('/auth/logout').set('Cookie', cookie);
    expect(out.status).toBe(204);

    const after = await request(app).post('/auth/refresh').set('Cookie', cookie);
    expect(after.status).toBe(401);
  });
});

describe('GET /auth/me — protection (A7)', () => {
  it('401 without token, 401 with garbage token, 200 with a valid token', async () => {
    const reg = await request(app).post('/auth/register').send({
      email: 'me@mail.com',
      password: 'super-secret-1',
      displayName: 'Mia',
      role: 'teacher',
    });

    const none = await request(app).get('/auth/me');
    const bad = await request(app)
      .get('/auth/me')
      .set('Authorization', 'Bearer garbage.token.here');
    const good = await request(app)
      .get('/auth/me')
      .set('Authorization', `Bearer ${reg.body.accessToken}`);

    expect(none.status).toBe(401);
    expect(bad.status).toBe(401);
    expect(good.status).toBe(200);
    expect(good.body.user.email).toBe('me@mail.com');
  });
});

describe('GET /health + 404 format (A5)', () => {
  it('health returns ok', async () => {
    const res = await request(app).get('/health');
    expect(res.status).toBe(200);
    expect(res.body.status).toBe('ok');
  });

  it('unknown route → 404 with the single error format', async () => {
    const res = await request(app).get('/nope');
    expect(res.status).toBe(404);
    expect(res.body).toEqual({ error: { code: 'NOT_FOUND', message: expect.any(String) } });
  });
});

describe('RATE LIMITING (A11)', () => {
  it('blocks after the auth limit is reached in the window', async () => {
    let last;
    for (let i = 0; i < 10; i++) {
      last = await request(floodApp)
        .post('/auth/login')
        .send({ email: 'flood@mail.com', password: 'whatever-123' });
      if (last.status === 429) break;
    }
    expect(last!.status).toBe(429);
    expect(last!.body.error.code).toBe('RATE_LIMITED');
  }, 30_000);
});
