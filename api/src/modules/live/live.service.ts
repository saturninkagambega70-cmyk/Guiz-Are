/**
 * Module Live (AD1 — quiz en direct temps réel via WebSocket).
 *
 * Principes :
 *  - Les questions et bonne réponse restent dans QuestionModel (R1) — le live
 *    ne diffusera que des questions PUBLICES (sans correctIndex).
 *  - La deadline est calculée SÉRIE (R2) et stockée dans LiveRooms.
 *  - Les réponses de students sont diffusées vivants : teacher voit qui
 *    a répondu en temps réel (le detail de correction reste après soumission).
 */
import { AppError } from '../../core/errors.js';
import { QuizModel } from '../quizzes/quiz.model.js';
import { QuestionModel } from '../quizzes/quiz.model.js';
import { LiveRooms } from './live.ws.js';

export interface LiveSubmission {
  studentId: string;
  questionId: string;
  selectedIndex: number;
  at?: Date;
}

export interface LiveState {
  quizId: string;
  status: 'live';
  deadlineAt: Date;
  questions: Array<{ id: string; text: string; choices: string[]; order: number }>;
  submissions: LiveSubmission[];
}

async function publicQuestions(quizId: string) {
  const qs = await QuestionModel.find({ quizId }).sort({ order: 1 }).select('text choices order');
  return qs.map((q) => ({ id: String(q._id), text: q.text, choices: q.choices, order: q.order }));
}

async function assertTeacherOwns(
  actor: { userId: string },
  quiz: { teacherId: unknown },
): Promise<void> {
  if (String(quiz.teacherId) !== actor.userId)
    throw AppError.forbidden('Only the teacher can manage the live quiz');
}

async function assertMember(quiz: { courseId: unknown }, studentId: string): Promise<void> {
  const { CourseModel } = await import('../courses/course.model.js');
  const course = await CourseModel.findById(String(quiz.courseId));
  if (!course || !course.studentIds.some((id) => String(id) === studentId)) {
    throw AppError.notFound('Quiz not found'); // A7 — anti-fuite
  }
}

export const liveService = {
  async start(actor: { userId: string }, quizId: string): Promise<LiveState> {
    const quiz = await QuizModel.findById(quizId);
    if (!quiz) throw AppError.notFound('Quiz not found');
    await assertTeacherOwns(actor, quiz);
    if (quiz.status === 'live') throw AppError.conflict('Live quiz already started');
    if (quiz.status === 'closed') throw AppError.conflict('A closed quiz cannot be restarted');

    const deadlineAt = new Date(Date.now() + quiz.timeLimitSeconds * 1000); // R2
    quiz.status = 'live';
    await quiz.save();

    const questions = await publicQuestions(quizId);
    await LiveRooms.start(quizId, deadlineAt, questions);
    return {
      quizId,
      status: 'live',
      deadlineAt,
      questions,
      submissions: LiveRooms.submissionsFor(quizId),
    };
  },

  async end(actor: { userId: string }, quizId: string): Promise<void> {
    const quiz = await QuizModel.findById(quizId);
    if (!quiz) throw AppError.notFound('Quiz not found');
    await assertTeacherOwns(actor, quiz);
    if (quiz.status !== 'live') throw AppError.conflict('Live quiz not active');
    quiz.status = 'closed';
    await quiz.save();
    await LiveRooms.end(quizId);
  },

  async state(actor: { userId: string; role: string }, quizId: string): Promise<LiveState> {
    const quiz = await QuizModel.findById(quizId);
    if (!quiz || quiz.status !== 'live') throw AppError.conflict('Live quiz not active');
    if (actor.role === 'student') await assertMember(quiz, actor.userId);
    return {
      quizId,
      status: 'live',
      deadlineAt:
        LiveRooms.deadlineFor(quizId) ?? new Date(Date.now() + quiz.timeLimitSeconds * 1000),
      questions: await publicQuestions(quizId),
      submissions: LiveRooms.submissionsFor(quizId),
    };
  },

  /** WS — un student répond → broadcast temporaire au reste du live (pas de correction). */
  async onAnswer(quizId: string, submission: LiveSubmission): Promise<void> {
    LiveRooms.addSubmission(quizId, submission);
    await LiveRooms.broadcastAnswer(quizId, submission);
  },
};
