import { Types } from 'mongoose';
import { AppError } from '../../core/errors.js';
import type { Role } from '../../core/security.js';
import { courseService } from '../courses/course.service.js';
import { LessonCompletionModel, LessonModel, type Lesson, type LessonStatus } from './lesson.model.js';

export interface Actor { userId: string; role: Role; }

function serialize(l: Lesson & { _id: Types.ObjectId }) {
  return {
    id: String(l._id),
    courseId: String(l.courseId),
    teacherId: String(l.teacherId),
    title: l.title,
    content: l.content,
    section: l.section ?? 'Part 1',
    order: l.order,
    status: l.status,
    createdAt: l.createdAt,
    updatedAt: l.updatedAt,
  };
}

export const lessonService = {
  async create(actor: Actor, input: { courseId: string; title: string; content?: string; section?: string; order?: number; status?: LessonStatus }) {
    if (actor.role !== 'teacher') throw AppError.forbidden('Only a teacher can create a lesson');
    const course = await courseService.assertAccess(actor, input.courseId);
    if (String(course.teacherId) !== actor.userId) throw AppError.forbidden('You can only create lessons in your own course');
    const count = await LessonModel.countDocuments({ courseId: course._id });
    const doc = await LessonModel.create({
      courseId: course._id, teacherId: new Types.ObjectId(actor.userId),
      title: input.title, content: input.content ?? '', section: input.section ?? 'Part 1',
      order: input.order ?? count, status: input.status ?? 'draft',
    });
    return serialize(doc);
  },

  async listByCourse(actor: Actor | null, courseId: string) {
    const course = actor ? await courseService.assertAccess(actor, courseId) : await courseService.getById(null, courseId);
    const isOwner = actor ? String((course as any).teacherId) === actor.userId : false;
    const courseObjId = (course as any)._id ?? new Types.ObjectId((course as any).id);
    const filter: Record<string, unknown> = { courseId: courseObjId };
    if (!isOwner) filter.status = 'published';
    const items = await LessonModel.find(filter).sort({ order: 1, createdAt: 1 });
    const completedIds = actor ? new Set((await LessonCompletionModel.find({ userId: new Types.ObjectId(actor.userId), lessonId: { $in: items.map(i => i._id) } }).select('lessonId')).map(c => String(c.lessonId))) : new Set<string>();
    return { items: items.map(l => ({ ...serialize(l), completed: completedIds.has(String(l._id)) })) };
  },

  async getById(actor: Actor | null, lessonId: string) {
    if (!Types.ObjectId.isValid(lessonId)) throw AppError.notFound('Lesson not found');
    const lesson = await LessonModel.findById(lessonId);
    if (!lesson) throw AppError.notFound('Lesson not found');
    const courseId = String(lesson.courseId);
    if (!actor) { if (lesson.status !== 'published') throw AppError.notFound('Lesson not found'); }
    else if (actor.role === 'teacher') { const ok = await courseService.isOwner(courseId, actor.userId); if (!ok) throw AppError.notFound('Lesson not found'); }
    else { if (lesson.status !== 'published') throw AppError.notFound('Lesson not found'); await courseService.assertMember(courseId, actor.userId); }
    const completed = actor ? await LessonCompletionModel.exists({ lessonId: lesson._id, userId: new Types.ObjectId(actor.userId) }) : null;
    return { lesson: { ...serialize(lesson), completed: !!completed } };
  },

  async complete(actor: Actor, lessonId: string) {
    const { lesson } = await this.getById(actor, lessonId);
    if (!actor || actor.role !== 'student') throw AppError.forbidden('Only students can mark lessons complete');
    await LessonCompletionModel.updateOne(
      { lessonId: new Types.ObjectId(lessonId), userId: new Types.ObjectId(actor.userId) },
      { $setOnInsert: { completedAt: new Date() } },
      { upsert: true },
    );
    return { completed: true, lessonId: lesson.id };
  },

  async remove(actor: Actor, lessonId: string) {
    if (!Types.ObjectId.isValid(lessonId)) throw AppError.notFound('Lesson not found');
    const lesson = await LessonModel.findById(lessonId);
    if (!lesson) throw AppError.notFound('Lesson not found');
    if (actor.role !== 'teacher' || String(lesson.teacherId) !== actor.userId) throw AppError.notFound('Lesson not found');
    await LessonCompletionModel.deleteMany({ lessonId: lesson._id });
    await LessonModel.deleteOne({ _id: lesson._id });
    return { deleted: true };
  },
};
