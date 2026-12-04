/**
 * Quiz + Questions (A8 — ressources 2 et 3).
 *
 * Règle R1 la plus sensible du sujet : la réponse correcte ne doit JAMAIS quitter le serveur
 * avant la soumission. On ne garde donc PAS les réponses dans un champ lisible par défaut :
 * `correctIndex` est select:false, et le mapper côté service le retire toujours des réponses
 * list/get. Il ne réapparaît que dans les RÉSULTATS après soumission (C4/C5).
 */
import { Schema, model, type HydratedDocument, type Types } from 'mongoose';

export interface Question {
  _id: Types.ObjectId;
  quizId: Types.ObjectId;
  text: string;
  choices: string[]; // 2..6 propositions
  correctIndex: number; // JAMAIS sérialisé avant soumission (R1)
  points: number;
  order: number;
}

const questionSchema = new Schema<Question>(
  {
    quizId: { type: Schema.Types.ObjectId, ref: 'Quiz', required: true, index: true },
    text: { type: String, required: true, trim: true, maxlength: 500 },
    choices: {
      type: [String],
      required: true,
      validate: [
        { validator: (v: string[]) => v.length >= 2 && v.length <= 6, message: '2 to 6 choices' },
        {
          validator: (v: string[]) => v.every((c) => c.trim().length > 0),
          message: 'empty choice',
        },
      ],
    },
    correctIndex: { type: Number, required: true, select: false }, // R1
    points: { type: Number, default: 1, min: 1, max: 100 },
    order: { type: Number, required: true, min: 0 },
  },
  { timestamps: false },
);

// A10 — les questions sont listées par quiz, triées par ordre.
questionSchema.index({ quizId: 1, order: 1 });

export type QuestionDoc = HydratedDocument<Question>;
export const QuestionModel = model<Question>('Question', questionSchema);

export type QuizStatus = 'draft' | 'published' | 'closed' | 'live'; // AD1 — le 'live' active le broadcast WS

export interface Quiz {
  _id: Types.ObjectId;
  courseId: Types.ObjectId;
  teacherId: Types.ObjectId; // dupliqué pour une autorisation objet simple et rapide (A7)
  title: string;
  description: string;
  section: string;
  status: QuizStatus;
  /** AD1 — deadline du live (calculée serveur). Only set when status === 'live'. */
  deadlineAt: Date | null;
  /** R2 : durée en secondes. Le serveur calcule deadlinesFrom = createdAt/publish time. */
  timeLimitSeconds: number;
  /** R3 : false → une seule tentative par étudiant. */
  allowMultipleAttempts: boolean;
  /** Fenêtre d'ouverture (optionnelle) — le serveur rejette tout en dehors. */
  opensAt: Date | null;
  closesAt: Date | null;
  questionCount: number; // dénormalisé pour l'affichage liste
  totalPoints: number;
  createdAt: Date;
  updatedAt: Date;
}

const quizSchema = new Schema<Quiz>(
  {
    courseId: { type: Schema.Types.ObjectId, ref: 'Course', required: true, index: true },
    teacherId: { type: Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    title: { type: String, required: true, trim: true, maxlength: 120 },
    description: { type: String, default: '', maxlength: 1000 },
    section: { type: String, default: 'Part 1', trim: true, maxlength: 120 },
    status: { type: String, enum: ['draft', 'published', 'closed', 'live'], default: 'draft' },
    deadlineAt: { type: Date, default: null },
    timeLimitSeconds: { type: Number, required: true, min: 10, max: 7200 },
    allowMultipleAttempts: { type: Boolean, default: false },
    opensAt: { type: Date, default: null },
    closesAt: { type: Date, default: null },
    questionCount: { type: Number, default: 0 },
    totalPoints: { type: Number, default: 0 },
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

// A10 — liste des quiz d'un cours (filtre + tri).
quizSchema.index({ courseId: 1, status: 1, createdAt: -1 });

export type QuizDoc = HydratedDocument<Quiz>;
export const QuizModel = model<Quiz>('Quiz', quizSchema);
