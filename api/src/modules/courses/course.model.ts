/**
 * Course (A8 — ressource 1 de 4 liées : courses → quizzes → questions → attempts).
 * Un étudiant rejoint un cours avec un CODE à 6 caractères (fonction core C2).
 */
import { Schema, model, type HydratedDocument, type Types } from 'mongoose';

export interface Course {
  _id: Types.ObjectId;
  code: string; // code de rejoindre, unique
  name: string;
  description: string;
  teacherId: Types.ObjectId; // propriétaire (A7 : seul le teacher propriétaire administre)
  studentIds: Types.ObjectId[]; // membres du cours
  /** Minimum score ratio (0-100) required on each published quiz to earn a certificate. */
  passThreshold: number;
  createdAt: Date;
  updatedAt: Date;
}

const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // sans I/O/0/1 (lisibilité)

export function generateCourseCode(length = 6): string {
  let out = '';
  for (let i = 0; i < length; i++) out += alphabet[Math.floor(Math.random() * alphabet.length)];
  return out;
}

const courseSchema = new Schema<Course>(
  {
    code: { type: String, required: true, unique: true, uppercase: true, index: true },
    name: { type: String, required: true, trim: true, maxlength: 120 },
    description: { type: String, default: '', maxlength: 500 },
    teacherId: { type: Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    studentIds: [{ type: Schema.Types.ObjectId, ref: 'User', index: true }],
    passThreshold: { type: Number, default: 70, min: 1, max: 100 },
  },
  {
    timestamps: true,
    toJSON: {
      transform(_doc, ret) {
        const r = ret as unknown as Record<string, unknown>;
        delete r.__v;
        return r;
      },
    },
  },
);

// A10 — liste « mes cours » triée par création.
courseSchema.index({ teacherId: 1, createdAt: -1 });

export type CourseDoc = HydratedDocument<Course>;
export const CourseModel = model<Course>('Course', courseSchema);
