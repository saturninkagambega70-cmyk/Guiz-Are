import { Schema, model, Types } from 'mongoose';

export type LessonStatus = 'draft' | 'published';

export interface Lesson {
  courseId: Types.ObjectId;
  teacherId: Types.ObjectId;
  title: string;
  content: string;
  section: string;
  order: number;
  status: LessonStatus;
  createdAt: Date;
  updatedAt: Date;
}

const lessonSchema = new Schema<Lesson>(
  {
    courseId: { type: Schema.Types.ObjectId, ref: 'Course', required: true, index: true },
    teacherId: { type: Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    title: { type: String, required: true, trim: true, maxlength: 120 },
    content: { type: String, default: '', maxlength: 20000 },
    section: { type: String, default: 'Part 1', trim: true, maxlength: 120 },
    order: { type: Number, default: 0 },
    status: { type: String, enum: ['draft', 'published'], default: 'draft' },
  },
  { timestamps: true },
);

lessonSchema.index({ courseId: 1, order: 1, createdAt: 1 });

export const LessonModel = model<Lesson>('Lesson', lessonSchema);

export interface LessonCompletion {
  lessonId: Types.ObjectId;
  userId: Types.ObjectId;
  completedAt: Date;
}

const completionSchema = new Schema<LessonCompletion>(
  {
    lessonId: { type: Schema.Types.ObjectId, ref: 'Lesson', required: true, index: true },
    userId: { type: Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    completedAt: { type: Date, default: Date.now },
  },
  { timestamps: false },
);
completionSchema.index({ lessonId: 1, userId: 1 }, { unique: true });

export const LessonCompletionModel = model<LessonCompletion>('LessonCompletion', completionSchema);
