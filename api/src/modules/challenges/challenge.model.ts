/**
 * Challenge (coding exercise) — coding exercise style: instructions + editable files + tests.
 *
 * Unlike MCQ quizzes, correctness is determined by running the learner's code
 * against teacher-defined tests. The teacher owns the challenge through the course.
 */
import { Schema, model, type HydratedDocument, type Types } from 'mongoose';

export type ChallengeLanguage = 'html' | 'css' | 'js' | 'python';
export type ChallengeStatus = 'draft' | 'published';

export interface ChallengeFile {
  name: string;
  content: string;
  editable: boolean;
}

export interface ChallengeTest {
  /** Stable id used to report per-test results. */
  id: string;
  /** Human-readable label shown to the learner, e.g. "You should have an h1 element". */
  text: string;
  /**
   * Executable assertion. For JS/HTML/CSS it runs in a sandbox with `code`, `files`,
   * `document` (HTML/CSS) and an `assert(condition, message)` helper. For Python it
   * is Python code that may raise AssertionError / print FAIL.
   */
  code: string;
}

export interface Challenge {
  _id: Types.ObjectId;
  courseId: Types.ObjectId;
  teacherId: Types.ObjectId;
  title: string;
  description: string;
  section: string;
  language: ChallengeLanguage;
  /** Seed files shown in the editor. At least one file must be editable. */
  files: ChallengeFile[];
  tests: ChallengeTest[];
  order: number;
  status: ChallengeStatus;
  createdAt: Date;
  updatedAt: Date;
}

const fileSchema = new Schema<ChallengeFile>(
  {
    name: { type: String, required: true, trim: true, maxlength: 80 },
    content: { type: String, required: true, default: '', maxlength: 20_000 },
    editable: { type: Boolean, required: true, default: true },
  },
  { _id: false },
);

const testSchema = new Schema<ChallengeTest>(
  {
    id: { type: String, required: true, trim: true, maxlength: 80 },
    text: { type: String, required: true, trim: true, maxlength: 300 },
    code: { type: String, required: true, maxlength: 10_000 },
  },
  { _id: false },
);

const challengeSchema = new Schema<Challenge>(
  {
    courseId: { type: Schema.Types.ObjectId, ref: 'Course', required: true, index: true },
    teacherId: { type: Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    title: { type: String, required: true, trim: true, maxlength: 120 },
    description: { type: String, default: '', maxlength: 5_000 },
    section: { type: String, default: 'Part 1', trim: true, maxlength: 120 },
    language: {
      type: String,
      required: true,
      enum: ['html', 'css', 'js', 'python'],
    },
    files: {
      type: [fileSchema],
      required: true,
      validate: [
        { validator: (v: ChallengeFile[]) => v.length >= 1 && v.length <= 8, message: '1 to 8 files' },
        { validator: (v: ChallengeFile[]) => v.some((f) => f.editable), message: 'At least one editable file' },
      ],
    },
    tests: {
      type: [testSchema],
      required: true,
      validate: [
        { validator: (v: ChallengeTest[]) => v.length >= 1 && v.length <= 30, message: '1 to 30 tests' },
      ],
    },
    order: { type: Number, required: true, min: 0, default: 0 },
    status: { type: String, enum: ['draft', 'published'], default: 'draft' },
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

challengeSchema.index({ courseId: 1, status: 1, order: 1 });
challengeSchema.index({ courseId: 1, createdAt: -1 });

export type ChallengeDoc = HydratedDocument<Challenge>;
export const ChallengeModel = model<Challenge>('Challenge', challengeSchema);
