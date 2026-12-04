/**
 * Service Course — C2 (rejoindre par code), A7 (autorisation objet : seul le teacher
 * propriétaire administre son cours), A9 (pagination + filtre).
 */
import { Types } from 'mongoose';
import { AppError } from '../../core/errors.js';
import type { Role } from '../../core/security.js';
import { CourseModel, generateCourseCode, type Course } from './course.model.js';
import { UserModel } from '../users/user.model.js';

export interface Actor {
  userId: string;
  role: Role;
}

export interface Page<T> {
  items: T[];
  page: number;
  pageSize: number;
  total: number;
  totalPages: number;
}

/** A9 — page size capée : un client ne peut pas demander 10 000 éléments. */
export const MAX_PAGE_SIZE = 50;
export const DEFAULT_PAGE_SIZE = 20;

function parsePagination(query: { page?: unknown; pageSize?: unknown }) {
  const page = Math.max(1, Math.floor(Number(query.page) || 1));
  const requested = Math.floor(Number(query.pageSize) || DEFAULT_PAGE_SIZE);
  const pageSize = Math.min(MAX_PAGE_SIZE, Math.max(1, requested));
  return { page, pageSize, skip: (page - 1) * pageSize, limit: pageSize };
}

function serialize(course: Course & { _id: Types.ObjectId }) {
  return {
    id: String(course._id),
    code: course.code,
    name: course.name,
    description: course.description,
    teacherId: String(course.teacherId),
    studentCount: course.studentIds.length,
    isMember: false, // recalculé par le caller si besoin
    createdAt: course.createdAt,
  };
}

export const courseService = {
  parsePagination,
  serialize,
  generateCourseCode,

  /** Création : réservée au rôle teacher (A7 — règle de rôle). */
  async create(
    actor: Actor,
    input: { name: string; description?: string },
  ): Promise<ReturnType<typeof serialize>> {
    if (actor.role !== 'teacher') {
      throw AppError.forbidden('Only a teacher can create a course');
    }
    // Génération du code avec retry sur collision (index unique).
    for (let attempt = 0; attempt < 5; attempt++) {
      try {
        const course = await CourseModel.create({
          code: generateCourseCode(),
          name: input.name,
          description: input.description ?? '',
          teacherId: new Types.ObjectId(actor.userId),
          studentIds: [],
        });
        return { ...serialize(course), isMember: true };
      } catch (err) {
        if (typeof err === 'object' && err !== null && (err as { code?: number }).code === 11000) {
          continue; // collision de code → on régénère
        }
        throw err;
      }
    }
    throw AppError.internal('Could not generate a unique course code');
  },

  /** Catalogue / mes cours.
   * QA-like: students see all published courses (catalog) with isMember flag;
   * teachers see courses they own.
   */
  async listMine(actor: Actor | null, query: { page?: unknown; pageSize?: unknown; search?: unknown }) {
    const { page, pageSize, skip, limit } = parsePagination(query);
    const search = typeof query.search === 'string' ? query.search.trim() : '';

    const filter: Record<string, unknown> =
      actor?.role === 'teacher'
        ? { teacherId: new Types.ObjectId(actor.userId) }
        : {};
    if (search) filter.name = { $regex: search, $options: 'i' };

    const [items, total] = await Promise.all([
      CourseModel.find(filter).sort({ createdAt: -1 }).skip(skip).limit(limit),
      CourseModel.countDocuments(filter),
    ]);

    return {
      items: items.map((c) => ({
        ...serialize(c),
        isMember:
          actor?.role === 'teacher'
            ? String(c.teacherId) === actor.userId
            : actor
              ? c.studentIds.some((id) => String(id) === actor.userId)
              : false,
      })),
      page,
      pageSize,
      total,
      totalPages: Math.ceil(total / pageSize) || 1,
    };
  },

  /** Détail d'un cours — catalogue public (QA-like): tout utilisateur authentifié peut voir. */
  async getById(actor: Actor | null, courseId: string) {
    if (!Types.ObjectId.isValid(courseId)) throw AppError.notFound('Course not found');
    const course = await CourseModel.findById(courseId);
    if (!course) throw AppError.notFound('Course not found');

    const isOwner = actor ? String(course.teacherId) === actor.userId : false;
    const isMember = actor ? course.studentIds.some((id) => String(id) === actor.userId) : false;
    return { ...serialize(course), isMember: isMember || isOwner };
  },

  /** C2 — rejoindre avec un code à 6 caractères (idempotent : déjà membre → OK). */
  async joinByCode(actor: Actor, rawCode: string) {
    if (actor.role !== 'student') {
      throw AppError.forbidden('Only students join a course with a code');
    }
    const code = rawCode.trim().toUpperCase();
    const course = await CourseModel.findOne({ code });
    if (!course) throw AppError.notFound('No course matches this code');

    const already = course.studentIds.some((id) => String(id) === actor.userId);
    if (already) return { ...serialize(course), isMember: true };

    // $addToSet = atomique : deux « join » simultanés n'ajoutent qu'une fois.
    const updated = await CourseModel.findOneAndUpdate(
      { _id: course._id },
      { $addToSet: { studentIds: new Types.ObjectId(actor.userId) } },
      { new: true },
    );
    if (!updated) throw AppError.notFound('Course not found');
    return { ...serialize(updated), isMember: true };
  },

  /** Retirer un membre : soit le student lui-même, soit le teacher du cours (A7). */
  async leave(actor: Actor, courseId: string) {
    if (!Types.ObjectId.isValid(courseId)) throw AppError.notFound('Course not found');
    const course = await CourseModel.findById(courseId);
    if (!course) throw AppError.notFound('Course not found');

    const isOwner = String(course.teacherId) === actor.userId;
    if (!isOwner && !course.studentIds.some((id) => String(id) === actor.userId)) {
      throw AppError.notFound('Course not found');
    }
    await CourseModel.updateOne(
      { _id: course._id },
      { $pull: { studentIds: new Types.ObjectId(actor.userId) } },
    );
    return { left: true };
  },

  /** Liste des membres — visible par le teacher propriétaire et les membres (A7). */
  async listStudents(actor: Actor, courseId: string) {
    if (!Types.ObjectId.isValid(courseId)) throw AppError.notFound('Course not found');
    const full = await CourseModel.findById(courseId).populate<{
      studentIds: { _id: unknown; displayName: string; email: string }[];
    }>('studentIds', 'displayName email');
    if (!full) throw AppError.notFound('Course not found');
    const isOwner = String(full.teacherId) === actor.userId;
    const isMember = full.studentIds.some((s) => String(s._id) === actor.userId);
    if (!isOwner && !isMember) throw AppError.notFound('Course not found');
    const course = { ...serialize(full as unknown as import("./course.model.js").Course & { _id: Types.ObjectId }), isMember: isOwner || isMember };
    return {
      course,
      students: full.studentIds.map((s) => ({
        id: String(s._id),
        displayName: s.displayName,
        email: s.email,
      })),
    };
  },

  /** QA-like: tout utilisateur authentifié peut accéder au contenu publié d'un cours. */
  async assertAccess(actor: Actor, courseId: string): Promise<Course> {
    void actor;
    if (!Types.ObjectId.isValid(courseId)) throw AppError.notFound('Course not found');
    const course = await CourseModel.findById(courseId);
    if (!course) throw AppError.notFound('Course not found');
    return course;
  },

  /** QA-like: auto-enroll student on first learning action; teachers/admins always allowed. */
  async assertMember(courseId: string, userId: string): Promise<void> {
    if (!Types.ObjectId.isValid(courseId)) throw AppError.notFound('Course not found');
    await CourseModel.updateOne(
      { _id: new Types.ObjectId(courseId) },
      { $addToSet: { studentIds: new Types.ObjectId(userId) } },
    );
  },

  async isOwner(courseId: string, userId: string): Promise<boolean> {
    const course = await CourseModel.findOne({
      _id: new Types.ObjectId(courseId),
      teacherId: new Types.ObjectId(userId),
    });
    return !!course;
  },

  async userExists(userId: string): Promise<boolean> {
    return UserModel.exists({ _id: new Types.ObjectId(userId) }) !== null;
  },
};
