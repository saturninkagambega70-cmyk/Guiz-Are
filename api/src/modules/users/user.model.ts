/**
 * Modèle User (A2 — un module par ressource).
 * Le mot de passe n'est JAMAIS sérialisé (select: false + toJSON filtré).
 */
import { Schema, model, type HydratedDocument, type Types } from 'mongoose';
import type { Role } from '../../core/security.js';

export interface User {
  _id: Types.ObjectId;
  email: string;
  displayName: string;
  passwordHash: string;
  role: Role;
  courseIds: Types.ObjectId[];
  createdAt: Date;
  updatedAt: Date;
}

const userSchema = new Schema<User>(
  {
    email: {
      type: String,
      required: true,
      unique: true, // index unique (A10)
      lowercase: true,
      trim: true,
      index: true,
    },
    displayName: { type: String, required: true, trim: true, maxlength: 80 },
    passwordHash: { type: String, required: true, select: false },
    role: { type: String, enum: ['teacher', 'student'], required: true },
    courseIds: [{ type: Schema.Types.ObjectId, ref: 'Course', index: true }],
  },
  {
    timestamps: true,
    toJSON: {
      transform(_doc, ret) {
        const r = ret as Record<string, unknown>;
        delete r.passwordHash;
        delete r.__v;
        return r;
      },
    },
  },
);

// A10 — index sur les champs de tri/filtre fréquents.
userSchema.index({ role: 1, createdAt: -1 });

export type UserDoc = HydratedDocument<User>;

export const UserModel = model<User>('User', userSchema);
