/**
 * Coding challenge submission — records the learner's files and test results.
 *
 * Results are produced by the server runner (or recorded after client run for
 * HTML/CSS preview flows). The server is the source of truth for stored history.
 */
import { Schema, model, type HydratedDocument, type Types } from 'mongoose';

export type SubmissionStatus = 'passed' | 'failed' | 'error' | 'timeout';

export interface SubmissionTestResult {
  testId: string;
  text: string;
  passed: boolean;
  message?: string;
}

export interface Submission {
  _id: Types.ObjectId;
  challengeId: Types.ObjectId;
  courseId: Types.ObjectId;
  userId: Types.ObjectId;
  files: { name: string; content: string }[];
  status: SubmissionStatus;
  results: SubmissionTestResult[];
  stdout: string;
  stderr: string;
  createdAt: Date;
}

const resultSchema = new Schema<SubmissionTestResult>(
  {
    testId: { type: String, required: true },
    text: { type: String, required: true },
    passed: { type: Boolean, required: true },
    message: { type: String, default: '' },
  },
  { _id: false },
);

const submissionSchema = new Schema<Submission>(
  {
    challengeId: { type: Schema.Types.ObjectId, ref: 'Challenge', required: true, index: true },
    courseId: { type: Schema.Types.ObjectId, ref: 'Course', required: true, index: true },
    userId: { type: Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    files: {
      type: [{ name: { type: String, required: true }, content: { type: String, required: true } }],
      default: [],
    },
    status: { type: String, enum: ['passed', 'failed', 'error', 'timeout'], required: true },
    results: { type: [resultSchema], default: [] },
    stdout: { type: String, default: '', maxlength: 20_000 },
    stderr: { type: String, default: '', maxlength: 20_000 },
  },
  {
    timestamps: { createdAt: true, updatedAt: false },
    toJSON: {
      transform(_doc, ret) {
        const r = ret as unknown as Record<string, unknown>;
        delete r.__v;
        return r;
      },
    },
  },
);

submissionSchema.index({ challengeId: 1, userId: 1, createdAt: -1 });

export type SubmissionDoc = HydratedDocument<Submission>;
export const SubmissionModel = model<Submission>('Submission', submissionSchema);
