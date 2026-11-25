/**
 * Données de démonstration (M2) — idempotent : relançable sans dupliquer.
 *
 *   npm run seed
 *
 * Crée :
 *   - 1 teacher + 3 students (comptes de démo, mots de passe affichés)
 *   - 1 cours avec un code de rejoindre FIXE (MWD4XK) pour la démo
 *   - 2 quiz publiés + 1 brouillon, avec questions
 *   - des tentatives soumises → leaderboard et stats réels
 *
 * Aucun secret ici : les mots de passe sont des identifiants de démo
 * explicitement destinés à être affichés (README "Run in 10 minutes").
 */
import mongoose from 'mongoose';

import { env } from '../src/config/env.js';
import { authService } from '../src/modules/auth/auth.service.js';
import { CourseModel } from '../src/modules/courses/course.model.js';
import { courseService } from '../src/modules/courses/course.service.js';
import { QuestionModel, QuizModel } from '../src/modules/quizzes/quiz.model.js';
import { quizService } from '../src/modules/quizzes/quiz.service.js';
import { AttemptModel } from '../src/modules/attempts/attempt.model.js';
import { UserModel } from '../src/modules/users/user.model.js';

const DEMO_PASSWORD = 'quizarena-demo-2026';
const FIXED_COURSE_CODE = 'MWD4XK';

async function ensureUser(email: string, displayName: string, role: 'teacher' | 'student') {
  const existing = await UserModel.findOne({ email });
  if (existing) return existing;
  // authService.register gère Argon2id + validation — même chemin que la prod.
  const result = await authService.register({ email, password: DEMO_PASSWORD, displayName, role });
  return result.user;
}

async function main() {
  await mongoose.connect(env.MONGODB_URI);
  console.log(`Connected to ${env.MONGODB_URI}`);

  // ---------------------------------------------------------------- Users
  const teacher = await ensureUser('teacher@quizarena.dev', 'Mme Dupont', 'teacher');
  const alice = await ensureUser('alice@quizarena.dev', 'Alice Bernard', 'student');
  const bob = await ensureUser('bob@quizarena.dev', 'Bob Martin', 'student');
  const carol = await ensureUser('carol@quizarena.dev', 'Carol Petit', 'student');

  const teacherActor = { userId: String(teacher._id), role: 'teacher' as const };
  const aliceActor = { userId: String(alice._id), role: 'student' as const };
  const bobActor = { userId: String(bob._id), role: 'student' as const };
  const carolActor = { userId: String(carol._id), role: 'student' as const };

  // ---------------------------------------------------------------- Course
  let course = await CourseModel.findOne({ name: 'Advanced Mobile Development' });
  if (!course) {
    const created = await courseService.create(teacherActor, {
      name: 'Advanced Mobile Development',
      description: 'Flutter + Node.js — quizzes for the T17 project.',
    });
    course = await CourseModel.findById(created.id);
  }
  if (!course) throw new Error('Seed: course creation failed');
  // Code FIXE pour la démo : l'étudiant tape MWD4XK dans l'app.
  if (course.code !== FIXED_COURSE_CODE) {
    await CourseModel.updateOne({ _id: course._id }, { $set: { code: FIXED_COURSE_CODE } });
    const refreshed = await CourseModel.findById(course._id);
    if (!refreshed) throw new Error('Seed: course vanished');
    course = refreshed;
  }
  const courseId = String(course._id);

  // Les 3 étudiants sont membres (le join réel reste testable via l'app).
  await CourseModel.updateOne(
    { _id: course._id },
    { $addToSet: { studentIds: { $each: [alice._id, bob._id, carol._id] } } },
  );

  // ---------------------------------------------------------------- Quizzes
  async function ensureQuiz(
    title: string,
    timeLimitSeconds: number,
    questions: { text: string; choices: string[]; correctIndex: number; points?: number }[],
    status: 'draft' | 'published',
  ) {
    let quiz = await QuizModel.findOne({ courseId, title });
    if (!quiz) {
      const created = await quizService.create(teacherActor, {
        courseId,
        title,
        timeLimitSeconds,
      });
      const id = String((created as { id: string }).id);
      const loaded = await QuizModel.findById(id);
      if (!loaded) throw new Error(`Seed: quiz "${title}" creation failed`);
      quiz = loaded;
    }
    const existingCount = await QuestionModel.countDocuments({ quizId: quiz._id });
    if (existingCount === 0) {
      for (const q of questions) {
        await quizService.addQuestion(teacherActor, String(quiz._id), q);
      }
    }
    if (quiz.status !== status) {
      await quizService.updateQuiz(teacherActor, String(quiz._id), { status });
      const refreshed = await QuizModel.findById(quiz._id);
      if (!refreshed) throw new Error(`Seed: quiz "${title}" vanished`);
      quiz = refreshed;
    }
    return quiz;
  }

  const quizFlutter = await ensureQuiz(
    'Flutter fundamentals',
    600, // 10 min
    [
      {
        text: 'Which widget rebuilds only when its own state changes?',
        choices: ['StatelessWidget', 'StatefulWidget', 'InheritedWidget', 'Container'],
        correctIndex: 1,
        points: 2,
      },
      {
        text: 'What does BLoC stand for?',
        choices: [
          'Business Logic Component',
          'Binary Local Cache',
          'Built-in Layout Controller',
          'Basic Lifecycle Container',
        ],
        correctIndex: 0,
        points: 2,
      },
      {
        text: 'Which package provides dependency injection here?',
        choices: ['provider', 'get_it', 'hive', 'path_provider'],
        correctIndex: 1,
        points: 1,
      },
      {
        text: 'Where must secrets NEVER be stored?',
        choices: [
          'In the repo',
          'In Keychain/Keystore',
          'In memory at runtime',
          'In a .env ignored file',
        ],
        correctIndex: 0,
        points: 2,
      },
      {
        text: 'go_router is used for:',
        choices: ['State management', 'Declarative navigation', 'HTTP calls', 'Local storage'],
        correctIndex: 1,
        points: 1,
      },
    ],
    'published',
  );

  const quizNode = await ensureQuiz(
    'Node.js & Express API',
    480, // 8 min
    [
      {
        text: 'Which hash is used for passwords here?',
        choices: ['SHA-1', 'Argon2id', 'MD5', 'bcrypt (default)'],
        correctIndex: 1,
        points: 2,
      },
      {
        text: 'A refresh token replay must:',
        choices: ['Be ignored', 'Revoke the whole token family', 'Return 200', 'Rotate silently'],
        correctIndex: 1,
        points: 3,
      },
      {
        text: 'Pagination page size is capped at:',
        choices: ['10', '20', '50', 'Unlimited'],
        correctIndex: 2,
        points: 1,
      },
      {
        text: 'Correct answers must reach the client:',
        choices: [
          'Before the quiz starts',
          'Never before submission',
          'In the access token',
          'Via a public endpoint',
        ],
        correctIndex: 1,
        points: 2,
      },
    ],
    'published',
  );

  await ensureQuiz(
    'Draft: mid-term review',
    900,
    [
      {
        text: 'This question is part of a draft quiz (not visible to students).',
        choices: ['True', 'False'],
        correctIndex: 0,
        points: 1,
      },
    ],
    'draft',
  );

  // ---------------------------------------------------------------- Attempts
  // Des tentatives déjà soumises → leaderboard (C6) et stats (C5) réels.
  async function ensureAttempt(
    actor: { userId: string; role: 'student' },
    quizId: string,
    answerPlan: number[], // index de réponse par ordre de question
  ) {
    const done = await AttemptModel.findOne({
      quizId: new mongoose.Types.ObjectId(quizId),
      studentId: new mongoose.Types.ObjectId(actor.userId),
      status: { $in: ['graded', 'expired', 'submitted'] },
    });
    if (done) return;

    const questions = await QuestionModel.find({ quizId: new mongoose.Types.ObjectId(quizId) })
      .select('+correctIndex')
      .sort({ order: 1 });
    if (questions.length === 0) return;

    const started = await quizService.startAttempt(actor, quizId);
    const attemptId = String(started.attempt.id);

    await quizService.submitAttempt(actor, attemptId, {
      answers: questions.map((q, i) => ({
        questionId: String(q._id),
        selectedIndex: answerPlan[i] ?? 0,
      })),
    });
  }

  const flutterId = String(quizFlutter._id);
  const nodeId = String(quizNode._id);

  // Alice : bonnes réponses → 1re du leaderboard.
  await ensureAttempt(aliceActor, flutterId, [1, 0, 1, 0, 1]);
  await ensureAttempt(aliceActor, nodeId, [1, 1, 2, 1]);

  // Bob : partiellement juste → 2e.
  await ensureAttempt(bobActor, flutterId, [1, 0, 0, 1, 1]);
  await ensureAttempt(bobActor, nodeId, [1, 0, 2, 1]);

  // Carol : réponses fausses sur Flutter → dernière place.
  await ensureAttempt(carolActor, flutterId, [0, 1, 0, 1, 0]);

  // ---------------------------------------------------------------- Recap
  const users = await UserModel.countDocuments();
  const courses = await CourseModel.countDocuments();
  const quizzes = await QuizModel.countDocuments({ status: 'published' });
  const attempts = await AttemptModel.countDocuments({ status: 'graded' });

  console.log(`
Seed complete.

  Accounts (password: ${DEMO_PASSWORD})
    teacher  teacher@quizarena.dev   (role: teacher)
    student  alice@quizarena.dev
    student  bob@quizarena.dev
    student  carol@quizarena.dev

  Course code for students: ${course.code}

  Data: ${users} users, ${courses} course(s), ${quizzes} published quiz(zes), ${attempts} graded attempt(s)
`);

  await mongoose.disconnect();
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
