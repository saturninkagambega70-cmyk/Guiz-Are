/**
 * Sessions de refresh (A6) — stockées HASHÉES, rotatives, révocables.
 * family = lignée de tokens : si un refresh est rejoué (vol), toute la famille est révoquée.
 */
import { Schema, model, type HydratedDocument } from 'mongoose';

const sessionSchema = new Schema(
  {
    userId: { type: Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    tokenHash: { type: String, required: true, unique: true },
    family: { type: String, required: true, index: true },
    expiresAt: { type: Date, required: true },
    revokedAt: { type: Date, default: null },
    replacedByHash: { type: String, default: null },
    usedAt: { type: Date, default: null }, // déjà consommé → rejoué = vol
  },
  { timestamps: true },
);

// TTL : MongoDB purge les sessions expirées (A10 index TTL sur le champ filtré).
sessionSchema.index({ expiresAt: 1 }, { expireAfterSeconds: 0 });

export type Session = HydratedDocument<unknown> & {
  userId: unknown;
  tokenHash: string;
  family: string;
  expiresAt: Date;
  revokedAt: Date | null;
  replacedByHash: string | null;
  usedAt: Date | null;
};

export const SessionModel = model('Session', sessionSchema);
