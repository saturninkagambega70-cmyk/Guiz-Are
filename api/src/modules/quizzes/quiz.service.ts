/**
 * Service Quiz — les 3 RÈGLES SERVEUR de la fiche T17 sont implémentées ici et
 * testées en premier (conseil §9 du prof : « design the server rules early, write their tests first »).
 *
 *  R1 — Les bonnes réponses ne quittent JAMAIS le serveur avant la soumission :
 *       QuestionModel.correctIndex a select:false ; toute lecture destinée à l'élève
 *       passe par toPublicQuestion() qui ne contient que text + choices.
 *  R2 — Le minuteur est imposé par le serveur : le client reçoit deadlineAt mais ne
 *       l'envoie jamais ; à la soumission le serveur compare submittedAt à deadlineAt
 *       et note comme « expired » si trop tard.
 *  R3 — Une seule tentative : clé unique (quizId, studentId, attemptIndex) en base,
 *       attemptIndex reste 0 tant que allowMultipleAttempts est false.
 */
import { Types } from 'mongoose';
import { AppError } from '../../core/errors.js';
import type { Role } from '../../core/security.js';
import { courseService } from '../courses/course.service.js';
import { AttemptModel, type Attempt } from '../attempts/attempt.model.js';
import { QuestionModel, QuizModel, type Question, type Quiz } from './quiz.model.js';

export interface Actor {
  userId: string;
  role: Role;
}

/** R1 — la seule forme d'une question destinée à un élève pendant le quiz. */
export function toPublicQuestion(q: Question) {
  return {
    id: String(q._id),
    text: q.text,
    choices: q.choices,
    points: q.points,
    order: q.order,
    // correctIndex ABSENT — R1
  };
}

function serializeQuiz(q: Quiz & { _id: Types.ObjectId }) {
  return {
    id: String(q._id),
    courseId: String(q.courseId),
    teacherId: String(q.teacherId),
    title: q.title,
    description: q.description,
    section: q.section ?? 'Part 1',
    status: q.status,
    timeLimitSeconds: q.timeLimitSeconds,
    allowMultipleAttempts: q.allowMultipleAttempts,
    opensAt: q.opensAt,
    closesAt: q.closesAt,
    questionCount: q.questionCount,
    totalPoints: q.totalPoints,
    createdAt: q.createdAt,
  };
}

/** Quiz visible par un élève : uniquement les quiz publiés (le membre est vérifié à part). */
function studentVisibleFilter() {
  return { status: 'published' as const };
}

/** A7 — le quiz appartient au teacher connecté, sinon 404 (pas de fuite d'existence). */
async function assertTeacherOwns(
  actor: Actor,
  quizId: string,
): Promise<Quiz & { _id: Types.ObjectId }> {
  if (!Types.ObjectId.isValid(quizId)) throw AppError.notFound('Quiz not found');
  const quiz = await QuizModel.findById(quizId);
  if (!quiz) throw AppError.notFound('Quiz not found');
  if (actor.role !== 'teacher' || String(quiz.teacherId) !== actor.userId) {
    throw AppError.notFound('Quiz not found');
  }
  return quiz;
}

/** A7 objet — un élève ne touche QUE ses propres tentatives (le teacher propriétaire aussi). */
async function loadOwnAttempt(actor: Actor, attemptId: string) {
  if (!Types.ObjectId.isValid(attemptId)) throw AppError.notFound('Attempt not found');
  const attempt = await AttemptModel.findById(attemptId);
  if (!attempt || (String(attempt.studentId) !== actor.userId && actor.role !== 'teacher')) {
    throw AppError.notFound('Attempt not found');
  }
  return attempt;
}

export const quizService = {
  serializeQuiz,
  toPublicQuestion,

  // ------------------------------------------------------------------ TEACHER

  async create(
    actor: Actor,
    input: {
      courseId: string;
      title: string;
      description?: string;
      section?: string;
      timeLimitSeconds: number;
      allowMultipleAttempts?: boolean;
      opensAt?: string | null;
      closesAt?: string | null;
    },
  ) {
    if (actor.role !== 'teacher') throw AppError.forbidden('Only a teacher can create a quiz');
    // A7 objet : on ne peut créer un quiz que dans SON cours.
    const course = await courseService.assertAccess(actor, input.courseId);
    if (String(course.teacherId) !== actor.userId) {
      throw AppError.forbidden('You can only create quizzes in your own course');
    }

    const quiz = await QuizModel.create({
      courseId: course._id,
      teacherId: new Types.ObjectId(actor.userId),
      title: input.title,
      description: input.description ?? '',
      section: input.section ?? 'Part 1',
      timeLimitSeconds: input.timeLimitSeconds,
      allowMultipleAttempts: input.allowMultipleAttempts ?? false,
      opensAt: input.opensAt ? new Date(input.opensAt) : null,
      closesAt: input.closesAt ? new Date(input.closesAt) : null,
    });
    return serializeQuiz(quiz);
  },

  async updateQuiz(
    actor: Actor,
    quizId: string,
    patch: Partial<{
      title: string;
      description: string;
      section: string;
      timeLimitSeconds: number;
      allowMultipleAttempts: boolean;
      status: 'draft' | 'published' | 'closed';
      opensAt: string | null;
      closesAt: string | null;
    }>,
  ) {
    const quiz = await assertTeacherOwns(actor, quizId);
    // Un quiz clos ne repasse pas en brouillon : historique d'évaluation stable.
    if (quiz.status === 'closed' && patch.status === 'draft') {
      throw AppError.conflict('A closed quiz cannot be reopened as draft');
    }
    const updated = await QuizModel.findOneAndUpdate(
      { _id: quiz._id },
      {
        ...(patch.title !== undefined ? { title: patch.title } : {}),
        ...(patch.description !== undefined ? { description: patch.description } : {}),
        ...(patch.section !== undefined ? { section: patch.section } : {}),
        ...(patch.timeLimitSeconds !== undefined
          ? { timeLimitSeconds: patch.timeLimitSeconds }
          : {}),
        ...(patch.allowMultipleAttempts !== undefined
          ? { allowMultipleAttempts: patch.allowMultipleAttempts }
          : {}),
        ...(patch.status !== undefined ? { status: patch.status } : {}),
        ...(patch.opensAt !== undefined
          ? { opensAt: patch.opensAt ? new Date(patch.opensAt) : null }
          : {}),
        ...(patch.closesAt !== undefined
          ? { closesAt: patch.closesAt ? new Date(patch.closesAt) : null }
          : {}),
      },
      { new: true },
    );
    return serializeQuiz(updated!);
  },

  async deleteQuiz(actor: Actor, quizId: string) {
    const quiz = await assertTeacherOwns(actor, quizId);
    // Un quiz avec des tentatives est archivé, jamais supprimé : on protège l'historique.
    const attempts = await AttemptModel.countDocuments({ quizId: quiz._id });
    if (attempts > 0) {
      throw AppError.conflict('This quiz has student attempts — close it instead of deleting it');
    }
    await QuestionModel.deleteMany({ quizId: quiz._id });
    await QuizModel.deleteOne({ _id: quiz._id });
    return { deleted: true };
  },

  async listForTeacher(
    actor: Actor,
    courseId: string,
    query: { page?: unknown; pageSize?: unknown },
  ) {
    const { page, pageSize, skip, limit } = courseService.parsePagination(query);
    const course = await courseService.assertAccess(actor, courseId);
    const filter = { courseId: course._id };
    const [items, total] = await Promise.all([
      QuizModel.find(filter).sort({ createdAt: -1 }).skip(skip).limit(limit),
      QuizModel.countDocuments(filter),
    ]);
    return {
      items: items.map(serializeQuiz),
      page,
      pageSize,
      total,
      totalPages: Math.ceil(total / pageSize) || 1,
    };
  },

  // ------------------------------------------------------------------ QUESTIONS

  async addQuestion(
    actor: Actor,
    quizId: string,
    input: { text: string; choices: string[]; correctIndex: number; points?: number },
  ) {
    await assertTeacherOwns(actor, quizId);

    if (input.correctIndex < 0 || input.correctIndex >= input.choices.length) {
      throw AppError.validation([
        { path: 'body.correctIndex', message: 'correctIndex out of range' },
      ]);
    }

    const quiz = (await QuizModel.findById(quizId))!;
    const count = await QuestionModel.countDocuments({ quizId: quiz._id });

    const question = await QuestionModel.create({
      quizId: quiz._id,
      text: input.text,
      choices: input.choices,
      correctIndex: input.correctIndex, // stocké, jamais exposé (R1)
      points: input.points ?? 1,
      order: count,
    });

    // Dénormalisation (A10/A8) : questionCount et totalPoints restent cohérents.
    await QuizModel.updateOne(
      { _id: quiz._id },
      { $inc: { questionCount: 1, totalPoints: input.points ?? 1 } },
    );

    // Retour TEACHER : le correctIndex est permis ici (il l'a lui-même saisi).
    return {
      id: String(question._id),
      text: question.text,
      choices: question.choices,
      correctIndex: question.correctIndex,
      points: question.points,
      order: question.order,
    };
  },

  async removeQuestion(actor: Actor, quizId: string, questionId: string) {
    await assertTeacherOwns(actor, quizId);
    const q = await QuestionModel.findOne({ _id: new Types.ObjectId(questionId), quizId });
    if (!q) throw AppError.notFound('Question not found');
    await q.deleteOne();
    await QuizModel.updateOne(
      { _id: new Types.ObjectId(quizId) },
      { $inc: { questionCount: -1, totalPoints: -q.points } },
    );
    return { deleted: true };
  },

  /** Questions pour le TEACHER (correctIndex inclus — c'est sa correction). */
  async listQuestionsForTeacher(actor: Actor, quizId: string) {
    await assertTeacherOwns(actor, quizId);
    const questions = await QuestionModel.find({ quizId: new Types.ObjectId(quizId) })
      .select('+correctIndex')
      .sort({ order: 1 });
    return {
      items: questions.map((q) => ({
        id: String(q._id),
        text: q.text,
        choices: q.choices,
        correctIndex: q.correctIndex,
        points: q.points,
        order: q.order,
      })),
    };
  },

  // ------------------------------------------------------------------ STUDENT

  /** Liste des quiz d'un cours pour un étudiant — AUCUN correctIndex (R1). */
  async listForStudent(
    actor: Actor | null,
    courseId: string,
    query: { page?: unknown; pageSize?: unknown },
  ) {
    const { page, pageSize, skip, limit } = courseService.parsePagination(query);
    if (actor) await courseService.assertMember(courseId, actor.userId); // A7 : membre uniquement

    const filter = { courseId: new Types.ObjectId(courseId), ...studentVisibleFilter() };
    const [items, total] = await Promise.all([
      QuizModel.find(filter).sort({ createdAt: -1 }).skip(skip).limit(limit),
      QuizModel.countDocuments(filter),
    ]);

    const attemptByQuiz = new Map<string, any>();
    if (actor) {
      const attempts = await AttemptModel.find({
        quizId: { $in: items.map((q) => q._id) },
        studentId: new Types.ObjectId(actor.userId),
      }).sort({ attemptIndex: -1 });
      for (const a of attempts) attemptByQuiz.set(String(a.quizId), a);
    }

    return {
      items: items.map((q) => {
        const attempt = attemptByQuiz.get(String(q._id));
        return {
          ...serializeQuiz(q),
          myAttempt: attempt
            ? {
                id: String(attempt._id),
                status: attempt.status,
                score: attempt.status === 'in_progress' ? null : attempt.score,
                submittedAt: attempt.submittedAt,
              }
            : null,
        };
      }),
      page,
      pageSize,
      total,
      totalPages: Math.ceil(total / pageSize) || 1,
    };
  },

  /**
   * Démarrage d'une tentative (C3 + R2 + R3).
   * - R3 : clé unique en base → si une tentative 0 existe déjà et que le quiz interdit
   *        les multiples, le create lève 11000 → mappé 409. Aucune fenêtre de course.
   * - R2 : deadlineAt = now + timeLimitSeconds, calculé ICI, côté serveur.
   */
  async startAttempt(actor: Actor, quizId: string) {
    if (actor.role !== 'student') throw AppError.forbidden('Only students take quizzes');
    const quiz = await QuizModel.findOne({ _id: new Types.ObjectId(quizId) });
    if (!quiz || quiz.status !== 'published') throw AppError.notFound('Quiz not found');

    await courseService.assertMember(String(quiz.courseId), actor.userId); // A7

    // Fenêtre d'ouverture (le serveur, pas le client, décide — R2 étendu).
    const now = new Date();
    if (quiz.opensAt && now < quiz.opensAt) throw AppError.forbidden('This quiz is not open yet');
    if (quiz.closesAt && now > quiz.closesAt) throw AppError.gone('This quiz is closed');

    const existing = await AttemptModel.countDocuments({
      quizId: quiz._id,
      studentId: new Types.ObjectId(actor.userId),
    });
    if (existing > 0 && !quiz.allowMultipleAttempts) {
      throw AppError.conflict('You have already taken this quiz'); // R3/C3
    }

    const attemptIndex = existing; // 0, 1, 2… l'unicité (quiz, student, index) reste garantie
    const deadlineAt = new Date(now.getTime() + quiz.timeLimitSeconds * 1000); // R2

    let attempt;
    try {
      attempt = await AttemptModel.create({
        quizId: quiz._id,
        courseId: quiz.courseId,
        studentId: new Types.ObjectId(actor.userId),
        attemptIndex,
        status: 'in_progress',
        startedAt: now,
        deadlineAt,
        answers: [],
        maxScore: quiz.totalPoints,
      });
    } catch (err) {
      // Collision concurrente sur la clé unique : deux « start » simultanés → le 2ᵉ échoue.
      if (typeof err === 'object' && err !== null && (err as { code?: number }).code === 11000) {
        throw AppError.conflict('You have already taken this quiz'); // R3
      }
      throw err;
    }

    // Questions SANS correctIndex (R1).
    const questions = await QuestionModel.find({ quizId: quiz._id }).sort({ order: 1 });
    return {
      attempt: {
        id: String(attempt._id),
        quizId: String(quiz._id),
        status: attempt.status,
        startedAt: attempt.startedAt,
        deadlineAt: attempt.deadlineAt, // affichage ; le serveur recalcule de toute façon à la soumission
        maxScore: attempt.maxScore,
      },
      quiz: serializeQuiz(quiz),
      questions: questions.map(toPublicQuestion), // R1 : pas de correctIndex
    };
  },

  /** Récupérer une tentative en cours (reprise après perte réseau). */
  async getAttempt(actor: Actor, attemptId: string) {
    const attempt = await loadOwnAttempt(actor, attemptId);
    const quiz = (await QuizModel.findById(attempt.quizId))!;
    const questions = await QuestionModel.find({ quizId: attempt.quizId })
      .select('+correctIndex')
      .sort({ order: 1 });

    return {
      attempt: {
        id: String(attempt._id),
        status: attempt.status,
        startedAt: attempt.startedAt,
        deadlineAt: attempt.deadlineAt,
        maxScore: attempt.maxScore,
        answers: attempt.answers.map((a) => ({
          questionId: String(a.questionId),
          selectedIndex: a.selectedIndex,
        })),
        score: attempt.status === 'in_progress' ? null : attempt.score,
        submittedAt: attempt.submittedAt,
      },
      quiz: serializeQuiz(quiz),
      // R1 : tant que non soumis, jamais de correctIndex.
      questions:
        attempt.status === 'in_progress'
          ? questions.map(toPublicQuestion)
          : questions.map((q) => ({ ...toPublicQuestion(q), correctIndex: q.correctIndex })),
    };
  },

  /**
   * SOUMISSION — le point critique.
   *  R2 : on lit l'heure SERVEUR. Si > deadlineAt → la tentative est « expired »,
   *       les réponses reçues après l'échéance sont ignorées (pas de triche d'horloge).
   *  R4 C4 : le NOTAGE est calculé ICI, jamais côté client.
   *  R1 : le correctIndex ne sort que maintenant, avec les résultats.
   */
  async submitAttempt(
    actor: Actor,
    attemptId: string,
    input: { answers: { questionId: string; selectedIndex: number }[] },
  ) {
    const attempt = await loadOwnAttempt(actor, attemptId);
    if (attempt.status !== 'in_progress') {
      throw AppError.conflict('This attempt is already submitted'); // R3
    }
    const now = new Date(); // R2 — horloge du serveur, seule référence

    const questions = await QuestionModel.find({ quizId: attempt.quizId })
      .select('+correctIndex')
      .sort({ order: 1 });
    const byId = new Map(questions.map((q) => [String(q._id), q]));

    // Un seul pass sur les réponses : on ne garde que celles qui référencent une vraie question
    // et un index de choix valide (le reste est rejeté proprement).
    const received = new Map<string, number>();
    const issues: { path: string; message: string }[] = [];
    for (const [i, a] of input.answers.entries()) {
      const q = byId.get(a.questionId);
      if (!q) {
        issues.push({ path: `body.answers.${i}.questionId`, message: 'Unknown question' });
        continue;
      }
      if (
        !Number.isInteger(a.selectedIndex) ||
        a.selectedIndex < 0 ||
        a.selectedIndex >= q.choices.length
      ) {
        issues.push({ path: `body.answers.${i}.selectedIndex`, message: 'Choice out of range' });
        continue;
      }
      received.set(a.questionId, a.selectedIndex);
    }
    if (issues.length > 0) throw AppError.validation(issues);

    const expired = now > attempt.deadlineAt; // R2
    const gradedPerQuestion: Attempt['perQuestion'] = [];
    let score = 0;
    let maxScore = 0;

    for (const q of questions) {
      maxScore += q.points;
      const selectedIndex = received.get(String(q._id));
      const answered = selectedIndex !== undefined && !expired;
      const earned = answered && selectedIndex === q.correctIndex ? q.points : 0;
      score += earned;
      gradedPerQuestion.push({
        questionId: q._id,
        selectedIndex: answered ? selectedIndex : -1,
        correctIndex: q.correctIndex, // R1 : dévoilé MAINTENANT uniquement
        points: q.points,
        earned,
      });
    }

    attempt.status = expired ? 'expired' : 'graded'; // C4 — posé par le serveur
    attempt.submittedAt = now;
    attempt.answers = [...received.entries()].map(([questionId, selectedIndex]) => ({
      questionId: new Types.ObjectId(questionId),
      selectedIndex,
    }));
    attempt.score = score;
    attempt.maxScore = maxScore;
    attempt.perQuestion = gradedPerQuestion;
    await attempt.save();

    return {
      result: {
        id: String(attempt._id),
        status: attempt.status, // 'graded' ou 'expired' (trop tard)
        expired,
        score,
        maxScore,
        submittedAt: attempt.submittedAt,
        // C5 — résultats par question.
        perQuestion: gradedPerQuestion.map((p) => ({
          questionId: String(p.questionId),
          earned: p.earned,
          points: p.points,
          correctIndex: p.correctIndex,
          yourAnswer: p.selectedIndex,
          correct: p.earned === p.points,
        })),
      },
    };
  },

  /**
   * C5/C6 — Résultats : l'élève voit SA correction ; le teacher voit TOUT le monde.
   * A7 objet : un élève ne voit jamais les résultats d'un autre élève.
   */
  async getResults(actor: Actor, attemptId: string) {
    const attempt = await AttemptModel.findById(attemptId);
    if (!attempt) throw AppError.notFound('Attempt not found');

    const isOwner = String(attempt.studentId) === actor.userId;
    if (isOwner) {
      if (attempt.status === 'in_progress') throw AppError.conflict('Attempt not submitted yet');
    } else if (actor.role === 'teacher') {
      const owns = await courseService.isOwner(String(attempt.courseId), actor.userId);
      if (!owns) throw AppError.notFound('Attempt not found'); // A7 objet
    } else {
      // Un étudiant qui n'est pas l'auteur : 404, pas de fuite d'existence.
      throw AppError.notFound('Attempt not found');
    }

    return {
      attempt: {
        id: String(attempt._id),
        quizId: String(attempt.quizId),
        studentId: String(attempt.studentId),
        status: attempt.status,
        score: attempt.score,
        maxScore: attempt.maxScore,
        submittedAt: attempt.submittedAt,
        perQuestion: attempt.perQuestion.map((p) => ({
          questionId: String(p.questionId),
          correctIndex: p.correctIndex,
          selectedIndex: p.selectedIndex,
          points: p.points,
          earned: p.earned,
        })),
      },
    };
  },

  /** C6 — leaderboard : classement du quiz (étudiants du cours + teacher propriétaire). */
  async leaderboard(actor: Actor, quizId: string) {
    const quiz = await QuizModel.findById(new Types.ObjectId(quizId));
    if (!quiz) throw AppError.notFound('Quiz not found');

    if (actor.role === 'teacher') {
      const owns = await courseService.isOwner(String(quiz.courseId), actor.userId);
      if (!owns) throw AppError.notFound('Quiz not found');
    } else {
      await courseService.assertMember(String(quiz.courseId), actor.userId);
    }

    // Meilleur essai par étudiant (si tentatives multiples autorisées).
    const rows = await AttemptModel.aggregate<{
      studentId: Types.ObjectId;
      bestScore: number;
      maxScore: number;
      submittedAt: Date | null;
      attempts: number;
    }>([
      { $match: { quizId: quiz._id, status: { $in: ['graded', 'expired'] } } },
      { $sort: { score: -1, submittedAt: 1 } },
      {
        $group: {
          _id: '$studentId',
          bestScore: { $first: '$score' },
          maxScore: { $first: '$maxScore' },
          submittedAt: { $first: '$submittedAt' },
          attempts: { $sum: 1 },
        },
      },
      { $sort: { bestScore: -1, submittedAt: 1 } },
      { $limit: 100 },
      {
        $project: {
          _id: 0,
          studentId: '$_id',
          bestScore: 1,
          maxScore: 1,
          submittedAt: 1,
          attempts: 1,
        },
      },
    ]);

    return {
      quizId: String(quiz._id),
      title: quiz.title,
      entries: rows.map((r, i) => ({
        rank: i + 1,
        studentId: String(r.studentId),
        score: r.bestScore,
        maxScore: r.maxScore,
        attempts: r.attempts,
        submittedAt: r.submittedAt,
      })),
    };
  },

  /** C5 — résultats agrégés par question, pour le teacher. */
  async questionStats(actor: Actor, quizId: string) {
    await assertTeacherOwns(actor, quizId);
    const rows = await AttemptModel.aggregate<{
      _id: Types.ObjectId;
      correct: number;
      total: number;
    }>([
      { $match: { quizId: new Types.ObjectId(quizId), status: { $in: ['graded', 'expired'] } } },
      { $unwind: '$perQuestion' },
      {
        $group: {
          _id: '$perQuestion.questionId',
          correct: {
            $sum: { $cond: [{ $eq: ['$perQuestion.earned', '$perQuestion.points'] }, 1, 0] },
          },
          total: { $sum: 1 },
        },
      },
    ]);

    const questions = await QuestionModel.find({ quizId: new Types.ObjectId(quizId) }).sort({
      order: 1,
    });
    return {
      items: questions.map((q) => {
        const row = rows.find((r) => String(r._id) === String(q._id));
        const total = row?.total ?? 0;
        return {
          questionId: String(q._id),
          text: q.text,
          attempts: total,
          correctCount: row?.correct ?? 0,
          correctRate: total === 0 ? null : Math.round(((row?.correct ?? 0) / total) * 100),
        };
      }),
    };
  },

  /** Mes résultats (C5) : liste paginée de mes tentatives notées. */
  async myAttempts(actor: Actor, query: { page?: unknown; pageSize?: unknown; quizId?: unknown }) {
    const { page, pageSize, skip, limit } = courseService.parsePagination(query);
    const filter: Record<string, unknown> = {
      studentId: new Types.ObjectId(actor.userId),
      status: { $in: ['graded', 'expired'] },
    };
    if (typeof query.quizId === 'string' && Types.ObjectId.isValid(query.quizId)) {
      filter.quizId = new Types.ObjectId(query.quizId);
    }
    const [items, total] = await Promise.all([
      AttemptModel.find(filter).sort({ submittedAt: -1 }).skip(skip).limit(limit),
      AttemptModel.countDocuments(filter),
    ]);
    return {
      items: items.map((a) => ({
        id: String(a._id),
        quizId: String(a.quizId),
        courseId: String(a.courseId),
        status: a.status,
        score: a.score,
        maxScore: a.maxScore,
        submittedAt: a.submittedAt,
      })),
      page,
      pageSize,
      total,
      totalPages: Math.ceil(total / pageSize) || 1,
    };
  },
};
