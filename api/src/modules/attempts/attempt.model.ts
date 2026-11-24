/**
 * Attempt (A8 — ressource 4 : courses → quizzes → questions → attempts).
 *
 * C3/R3 — « une seule tentative par étudiant sauf autorisation » est garantie par une
 *   CLÉ UNIQUE EN BASE (quizId, studentId, attemptIndex) :
 *   - quiz sans tentatives multiples → le service ne crée que attemptIndex=0 →
 *     toute 2ᵉ création (même concurrente) viole l'index → 11000 → 409.
 *   - quiz avec tentatives multiples → attemptIndex s'incrémente (0, 1, 2…), la clé reste unique.
 *   La règle est donc décidée par la base, pas par une lecture-then-écriture non atomique.
 *
 * R2 — startedAt / deadlineAt sont calculés PAR LE SERVEUR. Le client n'envoie jamais l'heure.
 * C4 — score et perQuestion ne sont posés que par le serveur au grading.
 */
import { Schema, model, type HydratedDocument, type Types } from 'mongoose';

export type AttemptStatus = 'in_progress' | 'submitted' | 'expired' | 'graded';

export interface AttemptAnswer {
  questionId: Types.ObjectId;
  selectedIndex: number;
}

export interface PerQuestionResult {
  questionId: Types.ObjectId;
  selectedIndex: number;
  correctIndex: number;
  points: number;
  earned: number;
}

export interface Attempt {
  _id: Types.ObjectId;
  quizId: Types.ObjectId;
  courseId: Types.ObjectId;
  studentId: Types.ObjectId;
  /** Numéro de tentative : 0 pour la plupart des quiz (index unique → C3/R3). */
  attemptIndex: number;
  status: AttemptStatus;
  startedAt: Date;
  /** R2 : startedAt + timeLimitSeconds — imposé par le serveur. */
  deadlineAt: Date;
  submittedAt: Date | null;
  answers: AttemptAnswer[];
  score: number;
  maxScore: number;
  perQuestion: PerQuestionResult[];
  createdAt: Date;
  updatedAt: Date;
}

const attemptSchema = new Schema<Attempt>(
  {
    quizId: { type: Schema.Types.ObjectId, ref: 'Quiz', required: true, index: true },
    courseId: { type: Schema.Types.ObjectId, ref: 'Course', required: true, index: true },
    studentId: { type: Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    attemptIndex: { type: Number, required: true, default: 0, min: 0 },
    status: {
      type: String,
      enum: ['in_progress', 'submitted', 'expired', 'graded'],
      default: 'in_progress',
    },
    startedAt: { type: Date, required: true },
    deadlineAt: { type: Date, required: true }, // R2 — calcul serveur
    submittedAt: { type: Date, default: null },
    answers: [
      {
        _id: false,
        questionId: { type: Schema.Types.ObjectId, ref: 'Question' },
        selectedIndex: { type: Number, min: 0 },
      },
    ],
    score: { type: Number, default: 0 },
    maxScore: { type: Number, default: 0 },
    perQuestion: [
      {
        _id: false,
        questionId: Schema.Types.ObjectId,
        selectedIndex: Number,
        correctIndex: Number,
        points: Number,
        earned: Number,
      },
    ],
  },
  { timestamps: true },
);

// C3/R3 — la clé d'unicité qui rend « une seule tentative » atomique (voir en-tête).
attemptSchema.index({ quizId: 1, studentId: 1, attemptIndex: 1 }, { unique: true });
// C6 — leaderboard : meilleur score par quiz, tri score DESC puis rapidité.
attemptSchema.index({ quizId: 1, score: -1, submittedAt: 1 });
// A10 — « mes tentatives » et vue par étudiant dans un cours.
attemptSchema.index({ studentId: 1, createdAt: -1 });
attemptSchema.index({ courseId: 1, studentId: 1 });

export type AttemptDoc = HydratedDocument<Attempt>;
export const AttemptModel = model<Attempt>('Attempt', attemptSchema);
