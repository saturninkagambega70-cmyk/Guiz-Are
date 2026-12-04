/**
 * Challenge service — CRUD + run/submit.
 *
 * Authorization follows the same object-access pattern as courses/quizzes:
 * teacher owns the course, students must be members. Existence is hidden as 404
 * when the actor has no access.
 */
import { Types } from 'mongoose';

import { AppError } from '../../core/errors.js';
import type { Role } from '../../core/security.js';
import { courseService } from '../courses/course.service.js';
import {
  ChallengeModel,
  type Challenge,
  type ChallengeFile,
  type ChallengeLanguage,
  type ChallengeStatus,
  type ChallengeTest,
} from './challenge.model.js';
import { runChallenge } from './challenge.runner.js';
import { SubmissionModel } from './submission.model.js';

export interface Actor {
  userId: string;
  role: Role;
}

function serializeChallenge(c: Challenge & { _id: Types.ObjectId }, includeTests = true) {
  return {
    id: String(c._id),
    courseId: String(c.courseId),
    teacherId: String(c.teacherId),
    title: c.title,
    description: c.description,
    section: c.section ?? 'Part 1',
    language: c.language,
    files: c.files.map((f) => ({ name: f.name, content: f.content, editable: f.editable })),
    ...(includeTests
      ? { tests: c.tests.map((t) => ({ id: t.id, text: t.text, code: t.code })) }
      : { tests: c.tests.map((t) => ({ id: t.id, text: t.text })) }),
    order: c.order,
    status: c.status,
    createdAt: c.createdAt,
    updatedAt: c.updatedAt,
  };
}

async function assertTeacherOwnsChallenge(actor: Actor, challengeId: string) {
  if (!Types.ObjectId.isValid(challengeId)) throw AppError.notFound('Challenge not found');
  const challenge = await ChallengeModel.findById(challengeId);
  if (!challenge) throw AppError.notFound('Challenge not found');
  if (actor.role !== 'teacher' || String(challenge.teacherId) !== actor.userId) {
    throw AppError.notFound('Challenge not found');
  }
  return challenge;
}

async function assertCanReadChallenge(actor: Actor | null, challengeId: string) {
  if (!Types.ObjectId.isValid(challengeId)) throw AppError.notFound('Challenge not found');
  const challenge = await ChallengeModel.findById(challengeId);
  if (!challenge) throw AppError.notFound('Challenge not found');

  const courseId = String(challenge.courseId);
  if (!actor) {
    if (challenge.status !== 'published') throw AppError.notFound('Challenge not found');
    return challenge;
  }
  if (actor.role === 'teacher') {
    const isOwner = await courseService.isOwner(courseId, actor.userId);
    if (!isOwner) throw AppError.notFound('Challenge not found');
    return challenge;
  }

  // Students only see published challenges in courses they belong to.
  if (challenge.status !== 'published') throw AppError.notFound('Challenge not found');
  await courseService.assertMember(courseId, actor.userId);
  return challenge;
}

export const challengeService = {
  serializeChallenge,

  async create(
    actor: Actor,
    input: {
      courseId: string;
      title: string;
      description?: string;
      section?: string;
      language: ChallengeLanguage;
      files: ChallengeFile[];
      tests: ChallengeTest[];
      order?: number;
      status?: ChallengeStatus;
    },
  ) {
    if (actor.role !== 'teacher') throw AppError.forbidden('Only a teacher can create a challenge');
    const course = await courseService.assertAccess(actor, input.courseId);
    if (String(course.teacherId) !== actor.userId) {
      throw AppError.forbidden('You can only create challenges in your own course');
    }

    const count = await ChallengeModel.countDocuments({ courseId: course._id });
    const challenge = await ChallengeModel.create({
      courseId: course._id,
      teacherId: new Types.ObjectId(actor.userId),
      title: input.title,
      description: input.description ?? '',
      section: input.section ?? 'Part 1',
      language: input.language,
      files: input.files,
      tests: input.tests,
      order: input.order ?? count,
      status: input.status ?? 'draft',
    });
    return serializeChallenge(challenge, true);
  },

  async listByCourse(actor: Actor | null, courseId: string) {
    const course = actor ? await courseService.assertAccess(actor, courseId) : await courseService.getById(null, courseId);
    const isOwner = actor ? String((course as any).teacherId ?? '') === actor.userId : false;

    const courseObjId = (course as any)._id ?? new Types.ObjectId((course as any).id);
    const filter: Record<string, unknown> = { courseId: courseObjId };
    if (!isOwner) filter.status = 'published';

    const items = await ChallengeModel.find(filter).sort({ order: 1, createdAt: 1 });
    const completedIds = actor
      ? new Set(
          (
            await SubmissionModel.find({
              userId: new Types.ObjectId(actor.userId),
              challengeId: { $in: items.map((c) => c._id) },
              status: 'passed',
            }).select('challengeId')
          ).map((s) => String(s.challengeId)),
        )
      : new Set<string>();

    return {
      items: items.map((c) => ({
        ...serializeChallenge(c, isOwner),
        completed: completedIds.has(String(c._id)),
      })),
    };
  },

  async getById(actor: Actor | null, challengeId: string) {
    const challenge = await assertCanReadChallenge(actor, challengeId);
    const isOwner = !!actor && actor.role === 'teacher' && String(challenge.teacherId) === actor.userId;
    const completed = actor
      ? await SubmissionModel.exists({
          userId: new Types.ObjectId(actor.userId),
          challengeId: challenge._id,
          status: 'passed',
        })
      : null;
    return { challenge: { ...serializeChallenge(challenge, isOwner), completed: !!completed } };
  },

  async update(
    actor: Actor,
    challengeId: string,
    patch: Partial<{
      title: string;
      description: string;
      section: string;
      language: ChallengeLanguage;
      files: ChallengeFile[];
      tests: ChallengeTest[];
      order: number;
      status: ChallengeStatus;
    }>,
  ) {
    const challenge = await assertTeacherOwnsChallenge(actor, challengeId);
    const updated = await ChallengeModel.findOneAndUpdate(
      { _id: challenge._id },
      {
        ...(patch.title !== undefined ? { title: patch.title } : {}),
        ...(patch.description !== undefined ? { description: patch.description } : {}),
        ...(patch.section !== undefined ? { section: patch.section } : {}),
        ...(patch.language !== undefined ? { language: patch.language } : {}),
        ...(patch.files !== undefined ? { files: patch.files } : {}),
        ...(patch.tests !== undefined ? { tests: patch.tests } : {}),
        ...(patch.order !== undefined ? { order: patch.order } : {}),
        ...(patch.status !== undefined ? { status: patch.status } : {}),
      },
      { new: true, runValidators: true },
    );
    return { challenge: serializeChallenge(updated!, true) };
  },

  async remove(actor: Actor, challengeId: string) {
    const challenge = await assertTeacherOwnsChallenge(actor, challengeId);
    await SubmissionModel.deleteMany({ challengeId: challenge._id });
    await ChallengeModel.deleteOne({ _id: challenge._id });
    return { deleted: true };
  },

  async run(
    actor: Actor,
    challengeId: string,
    files: { name: string; content: string }[],
  ) {
    const challenge = await assertCanReadChallenge(actor, challengeId);

    // Only allow overriding editable files; keep read-only files from the challenge.
    const byName = new Map(files.map((f) => [f.name, f.content]));
    const merged = challenge.files.map((f) => ({
      name: f.name,
      content: f.editable ? (byName.get(f.name) ?? f.content) : f.content,
    }));
    // Also accept new files sent by learner (useful for multi-file JS).
    for (const f of files) {
      if (!merged.some((m) => m.name === f.name)) merged.push({ name: f.name, content: f.content });
    }

    const run = await runChallenge(challenge.language, merged, challenge.tests, 2_000);

    await SubmissionModel.create({
      challengeId: challenge._id,
      courseId: challenge.courseId,
      userId: new Types.ObjectId(actor.userId),
      files: merged,
      status: run.status,
      results: run.results,
      stdout: run.stdout,
      stderr: run.stderr,
    });

    return run;
  },
};
