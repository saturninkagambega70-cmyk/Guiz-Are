import { Schema, model, type HydratedDocument, type Types } from 'mongoose';

export interface Certificate {
  _id: Types.ObjectId;
  courseId: Types.ObjectId;
  userId: Types.ObjectId;
  studentName: string;
  courseName: string;
  issuedAt: Date;
  verificationCode: string;
  passThreshold: number;
  passedQuizzes: number;
  totalQuizzes: number;
  averageScore: number;
  revokedAt: Date | null;
}

const certificateSchema = new Schema<Certificate>(
  {
    courseId: { type: Schema.Types.ObjectId, ref: 'Course', required: true, index: true },
    userId: { type: Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    studentName: { type: String, required: true, trim: true, maxlength: 120 },
    courseName: { type: String, required: true, trim: true, maxlength: 120 },
    issuedAt: { type: Date, required: true, default: () => new Date() },
    verificationCode: { type: String, required: true, unique: true, index: true },
    passThreshold: { type: Number, required: true, min: 1, max: 100 },
    passedQuizzes: { type: Number, required: true, min: 0 },
    totalQuizzes: { type: Number, required: true, min: 0 },
    averageScore: { type: Number, required: true, min: 0, max: 100 },
    revokedAt: { type: Date, default: null },
  },
  {
    timestamps: false,
    toJSON: {
      transform(_doc, ret) {
        const r = ret as unknown as Record<string, unknown>;
        delete r.__v;
        return r;
      },
    },
  },
);

certificateSchema.index({ courseId: 1, userId: 1 }, { unique: true });

export type CertificateDoc = HydratedDocument<Certificate>;
export const CertificateModel = model<Certificate>('Certificate', certificateSchema);
