/**
 * LiveRooms (AD1) — moteur temps réel des quiz en direct.
 *
 * Registre en mémoire des élèves/teacher connectés par quizId. Un WS connecté
 * reçoit `start` (deadline + questions publiques R1), `answer` (réponses
 * récentes d'autres étudiants) et `end` (fin du live).
 */
import type { Server } from 'http';
import type { WebSocket } from 'ws';
import { WebSocketServer } from 'ws';

import type { LiveSubmission } from './live.service.js';

interface RoomState {
  students: Map<WebSocket, string>; // socket → studentId
  teachers: Set<WebSocket>;
  submissions: LiveSubmission[];
  deadlineAt: Date | null;
  questions: unknown; // questions publiques (R1 — pas de correctIndex)
}

export const LiveRooms = {
  rooms: new Map<string, RoomState>(),

  room(quizId: string): RoomState {
    let r = this.rooms.get(quizId);
    if (!r) {
      r = {
        students: new Map(),
        teachers: new Set(),
        submissions: [],
        deadlineAt: null,
        questions: null,
      };
      this.rooms.set(quizId, r);
    }
    return r;
  },

  /** Démarrage du live : deadline + questions broadcastées aux élèves. */
  async start(quizId: string, deadlineAt: Date, questions: unknown): Promise<void> {
    const room = this.room(quizId);
    room.deadlineAt = deadlineAt;
    room.questions = questions;
    room.submissions = [];
    await this.broadcast([...room.students.keys()], {
      type: 'start',
      deadlineAt: deadlineAt.toISOString(),
      questions,
    });
  },

  /** Fin du live : broadcast `end` à tout le monde. */
  async end(quizId: string): Promise<void> {
    const room = this.room(quizId);
    await this.broadcast([...room.students.keys(), ...room.teachers], { type: 'end' });
  },

  addSubmission(quizId: string, submission: LiveSubmission): void {
    const room = this.room(quizId);
    room.submissions.push({ ...submission, at: new Date() });
    if (room.submissions.length > 500) room.submissions = room.submissions.slice(-200);
  },

  submissionsFor(quizId: string): LiveSubmission[] {
    return [...(this.rooms.get(quizId)?.submissions ?? [])];
  },

  deadlineFor(quizId: string): Date | null {
    return this.rooms.get(quizId)?.deadlineAt ?? null;
  },

  /** Enregistrer un connecté et lui envoyer le snapshot de son état. */
  join(quizId: string, socket: WebSocket, role: 'student' | 'teacher', studentId?: string): void {
    const room = this.room(quizId);
    if (role === 'student') {
      room.students.set(socket, studentId ?? 'unknown');
    } else {
      room.teachers.add(socket);
    }
    socket.send(
      JSON.stringify({
        type: 'start',
        deadlineAt: room.deadlineAt?.toISOString() ?? null,
        questions: room.questions,
        submissions: room.submissions.slice(-50),
      }),
    );
  },

  leave(socket: WebSocket): void {
    for (const room of this.rooms.values()) {
      room.students.delete(socket);
      room.teachers.delete(socket);
    }
  },

  async broadcastAnswer(quizId: string, submission: LiveSubmission): Promise<void> {
    const room = this.room(quizId);
    await this.broadcast([...room.students.keys(), ...room.teachers], {
      type: 'answer',
      studentId: submission.studentId,
      questionId: submission.questionId,
      selectedIndex: submission.selectedIndex,
      at: new Date().toISOString(),
    });
  },

  broadcast(sockets: Iterable<WebSocket>, payload: unknown): Promise<void> {
    const data = JSON.stringify(payload);
    return Promise.all(
      [...sockets].map((ws) =>
        ws.readyState === 1
          ? new Promise<void>((resolve) => ws.send(data, () => resolve()))
          : Promise.resolve(),
      ),
    ).then(() => undefined);
  },

  /** Attacher le hub à l'http server Express (server.ts). */
  attach(server: Server): void {
    const wss = new WebSocketServer({ noServer: true });
    server.on('upgrade', (req, socket, head) => {
      const match = /^\/ws\/live\/([a-fA-F0-9]{24})$/.exec(req.url ?? '');
      if (!match) {
        socket.write('HTTP/1.1 404 Not Found\r\n\r\n');
        socket.destroy();
        return;
      }
      wss.handleUpgrade(req, socket, head, (ws) => {
        void this.onConnection(match[1]!.toLowerCase(), ws);
      });
    });
  },

  async onConnection(quizId: string, socket: WebSocket): Promise<void> {
    socket.on('message', (raw) => {
      let msg: { type?: string; questionId?: string; selectedIndex?: number; studentId?: string };
      try {
        msg = JSON.parse(String(raw)) as typeof msg;
      } catch {
        return; // Malformé : ignore sans polluer le log.
      }
      if (msg.type === 'answer' && msg.questionId && typeof msg.selectedIndex === 'number') {
        void liveService.onAnswer(quizId, {
          studentId: String(msg.studentId ?? 'unknown'),
          questionId: msg.questionId,
          selectedIndex: msg.selectedIndex,
        });
      }
    });
    socket.on('close', () => this.leave(socket));
    socket.on('error', () => this.leave(socket));
    this.join(quizId, socket, 'student');
  },
};

// Import ici pour éviter le cycle ESM live.service ↔ live.ws
import { liveService } from './live.service.js';

export { liveService } from './live.service.js';

export default LiveRooms;
