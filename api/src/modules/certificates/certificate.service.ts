import crypto from 'node:crypto';
import { Types } from 'mongoose';
import PDFDocument from 'pdfkit';
import QRCode from 'qrcode';

import { AppError } from '../../core/errors.js';
import type { Role } from '../../core/security.js';
import { AttemptModel } from '../attempts/attempt.model.js';
import { courseService } from '../courses/course.service.js';
import { QuizModel } from '../quizzes/quiz.model.js';
import { UserModel } from '../users/user.model.js';
import { CertificateModel, type Certificate } from './certificate.model.js';

export interface Actor {
  userId: string;
  role: Role;
}

interface Eligibility {
  eligible: boolean;
  passThreshold: number;
  totalQuizzes: number;
  passedQuizzes: number;
  averageScore: number;
  missingQuizIds: string[];
}

function makeVerificationCode(): string {
  const raw = crypto.randomBytes(6).toString('hex').toUpperCase();
  return `QA-${raw.slice(0, 4)}-${raw.slice(4, 8)}-${raw.slice(8, 12)}`;
}

function serialize(cert: Certificate & { _id: Types.ObjectId }) {
  return {
    id: String(cert._id),
    courseId: String(cert.courseId),
    userId: String(cert.userId),
    studentName: cert.studentName,
    courseName: cert.courseName,
    issuedAt: cert.issuedAt,
    verificationCode: cert.verificationCode,
    passThreshold: cert.passThreshold,
    passedQuizzes: cert.passedQuizzes,
    totalQuizzes: cert.totalQuizzes,
    averageScore: cert.averageScore,
    revokedAt: cert.revokedAt,
  };
}

async function computeEligibility(actor: Actor, courseId: string): Promise<Eligibility> {
  const course = await courseService.assertAccess(actor, courseId);

  const quizzes = await QuizModel.find({
    courseId: course._id,
    status: { $in: ['published', 'closed'] },
  }).select('_id totalPoints');

  const passThreshold = course.passThreshold ?? 70;
  if (quizzes.length === 0) {
    return {
      eligible: false,
      passThreshold,
      totalQuizzes: 0,
      passedQuizzes: 0,
      averageScore: 0,
      missingQuizIds: [],
    };
  }

  const quizIds = quizzes.map((q) => q._id);
  const attempts = await AttemptModel.find({
    quizId: { $in: quizIds },
    studentId: new Types.ObjectId(actor.userId),
    status: { $in: ['graded', 'expired'] },
  }).select('quizId score maxScore');

  const bestByQuiz = new Map<string, number>();
  for (const a of attempts) {
    const ratio = a.maxScore > 0 ? (a.score / a.maxScore) * 100 : 0;
    const key = String(a.quizId);
    const prev = bestByQuiz.get(key);
    if (prev === undefined || ratio > prev) bestByQuiz.set(key, ratio);
  }

  const missingQuizIds: string[] = [];
  let passedQuizzes = 0;
  let scoreSum = 0;
  for (const quiz of quizzes) {
    const best = bestByQuiz.get(String(quiz._id));
    if (best !== undefined) scoreSum += best;
    if (best !== undefined && best >= passThreshold) {
      passedQuizzes += 1;
    } else {
      missingQuizIds.push(String(quiz._id));
    }
  }

  const totalQuizzes = quizzes.length;
  const averageScore = totalQuizzes > 0 ? Math.round(scoreSum / totalQuizzes) : 0;

  return {
    eligible: missingQuizIds.length === 0,
    passThreshold,
    totalQuizzes,
    passedQuizzes,
    averageScore,
    missingQuizIds,
  };
}

async function buildCertificatePdf(cert: Certificate & { _id: Types.ObjectId }): Promise<Buffer> {
  const verifyUrl = `https://quizarena.local/verify/${cert.verificationCode}`;
  const qr = await QRCode.toBuffer(verifyUrl, { type: 'png', margin: 1, width: 180 });

  return new Promise<Buffer>((resolve, reject) => {
    const doc = new PDFDocument({ size: 'A4', layout: 'landscape', margin: 48 });
    const chunks: Buffer[] = [];
    doc.on('data', (c) => chunks.push(Buffer.isBuffer(c) ? c : Buffer.from(c)));
    doc.on('end', () => resolve(Buffer.concat(chunks)));
    doc.on('error', reject);

    const pageW = doc.page.width;
    const pageH = doc.page.height;

    // Border
    doc.rect(24, 24, pageW - 48, pageH - 48).lineWidth(3).stroke('#0B3D2E');
    doc.rect(32, 32, pageW - 64, pageH - 64).lineWidth(1).stroke('#F1BE32');

    doc.fillColor('#0B3D2E').font('Helvetica-Bold').fontSize(18).text('QuizArena', 0, 60, {
      align: 'center',
    });
    doc.fillColor('#626262').font('Helvetica').fontSize(12).text('CERTIFICATE OF COMPLETION', 0, 88, {
      align: 'center',
    });

    doc.fillColor('#0B3D2E').font('Helvetica-Bold').fontSize(36).text('Certificate', 0, 140, {
      align: 'center',
    });

    doc.fillColor('#626262').font('Helvetica').fontSize(14).text('This certifies that', 0, 200, {
      align: 'center',
    });
    doc.fillColor('#0B3D2E').font('Helvetica-Bold').fontSize(30).text(cert.studentName, 60, 230, {
      align: 'center',
      width: pageW - 120,
    });

    doc.fillColor('#626262').font('Helvetica').fontSize(14).text('has successfully completed all required quizzes for', 0, 285, {
      align: 'center',
    });
    doc.fillColor('#0B3D2E').font('Helvetica-Bold').fontSize(24).text(cert.courseName, 60, 315, {
      align: 'center',
      width: pageW - 120,
    });

    doc.fillColor('#626262').font('Helvetica').fontSize(12).text(
      `Passed ${cert.passedQuizzes}/${cert.totalQuizzes} quizzes · Average ${cert.averageScore}% · Threshold ${cert.passThreshold}%`,
      0,
      360,
      { align: 'center' },
    );

    const issued = cert.issuedAt.toISOString().slice(0, 10);
    doc.fillColor('#0B3D2E').font('Helvetica').fontSize(12).text(`Issued on ${issued}`, 80, 430);
    doc.text(`Verification code: ${cert.verificationCode}`, 80, 450);
    doc.fillColor('#626262').fontSize(10).text(verifyUrl, 80, 470, { width: 420 });

    doc.image(qr, pageW - 220, 390, { width: 120 });
    doc.fillColor('#626262').fontSize(9).text('Scan to verify', pageW - 220, 515, {
      width: 120,
      align: 'center',
    });

    doc.end();
  });
}

export const certificateService = {
  async eligibility(actor: Actor, courseId: string) {
    const eligibility = await computeEligibility(actor, courseId);
    const existing = await CertificateModel.findOne({
      courseId: new Types.ObjectId(courseId),
      userId: new Types.ObjectId(actor.userId),
      revokedAt: null,
    });
    return { ...eligibility, certificate: existing ? serialize(existing) : null };
  },

  async issue(actor: Actor, courseId: string) {
    const course = await courseService.assertAccess(actor, courseId);
    if (actor.role !== 'student') {
      throw AppError.forbidden('Only students can claim a course certificate');
    }

    const existing = await CertificateModel.findOne({
      courseId: course._id,
      userId: new Types.ObjectId(actor.userId),
      revokedAt: null,
    });
    if (existing) return { certificate: serialize(existing), issued: false };

    const eligibility = await computeEligibility(actor, courseId);
    if (!eligibility.eligible) {
      throw AppError.conflict('Complete all required quizzes before claiming your certificate');
    }

    const user = await UserModel.findById(actor.userId).select('displayName email');
    if (!user) throw AppError.notFound('User not found');

    for (let attempt = 0; attempt < 5; attempt++) {
      try {
        const cert = await CertificateModel.create({
          courseId: course._id,
          userId: new Types.ObjectId(actor.userId),
          studentName: user.displayName || user.email,
          courseName: course.name,
          issuedAt: new Date(),
          verificationCode: makeVerificationCode(),
          passThreshold: eligibility.passThreshold,
          passedQuizzes: eligibility.passedQuizzes,
          totalQuizzes: eligibility.totalQuizzes,
          averageScore: eligibility.averageScore,
          revokedAt: null,
        });
        return { certificate: serialize(cert), issued: true };
      } catch (err) {
        if (typeof err === 'object' && err !== null && (err as { code?: number }).code === 11000) {
          const dup = await CertificateModel.findOne({
            courseId: course._id,
            userId: new Types.ObjectId(actor.userId),
            revokedAt: null,
          });
          if (dup) return { certificate: serialize(dup), issued: false };
          continue;
        }
        throw err;
      }
    }

    throw AppError.internal('Could not generate a unique verification code');
  },

  async getMine(actor: Actor, courseId: string) {
    await courseService.assertAccess(actor, courseId);
    const cert = await CertificateModel.findOne({
      courseId: new Types.ObjectId(courseId),
      userId: new Types.ObjectId(actor.userId),
      revokedAt: null,
    });
    return { certificate: cert ? serialize(cert) : null };
  },

  async downloadMine(actor: Actor, courseId: string): Promise<{ filename: string; buffer: Buffer }> {
    await courseService.assertAccess(actor, courseId);
    const cert = await CertificateModel.findOne({
      courseId: new Types.ObjectId(courseId),
      userId: new Types.ObjectId(actor.userId),
      revokedAt: null,
    });
    if (!cert) throw AppError.notFound('Certificate not found');
    const buffer = await buildCertificatePdf(cert);
    const safeName = cert.courseName.replace(/[^a-zA-Z0-9-_ ]/g, '').trim().replace(/\s+/g, '-');
    return { filename: `certificate-${safeName || 'course'}.pdf`, buffer };
  },

  async verify(code: string) {
    const cert = await CertificateModel.findOne({ verificationCode: code.trim().toUpperCase() });
    if (!cert) throw AppError.notFound('Certificate not found');
    return {
      valid: cert.revokedAt === null,
      certificate: serialize(cert),
    };
  },
};
