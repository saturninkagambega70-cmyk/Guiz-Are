/// LiveQuizBloc (AD1) — élément de temp réel d'un quiz live (WebSocket).
library;

import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'quizzes_bloc.dart';

// ------------------------------------------------------------------ états

sealed class LiveQuizState extends Equatable {
  const LiveQuizState();
  @override
  List<Object?> get props => [];
}

class LiveQuizLoading extends LiveQuizState {
  const LiveQuizLoading();
}

class LiveQuizConnected extends LiveQuizState {
  const LiveQuizConnected({
    required this.quizId,
    required this.deadlineAt,
    required this.questions,
  });
  final String quizId;
  final DateTime deadlineAt;
  final List<QuizQuestion> questions;

  LiveQuizConnected copyWith({
    List<QuizQuestion>? questions,
    DateTime? deadlineAt,
  }) => LiveQuizConnected(
    quizId: quizId,
    deadlineAt: deadlineAt ?? this.deadlineAt,
    questions: questions ?? this.questions,
  );

  @override
  List<Object?> get props => [quizId, deadlineAt, questions];
}

class LiveQuizEnded extends LiveQuizState {
  const LiveQuizEnded();
}

class LiveQuizSubmission extends LiveQuizState {
  const LiveQuizSubmission({
    required this.studentId,
    required this.questionId,
    required this.selectedIndex,
  });
  final String studentId;
  final String questionId;
  final int selectedIndex;

  @override
  List<Object?> get props => [studentId, questionId, selectedIndex];
}

// ------------------------------------------------------------------ événements

sealed class LiveQuizEvent extends Equatable {
  const LiveQuizEvent();
  @override
  List<Object?> get props => [];
}

class LiveQuizStartedEvent extends LiveQuizEvent {
  const LiveQuizStartedEvent(this.quizId);
  final String quizId;
  @override
  List<Object?> get props => [quizId];
}

class LiveQuizAnswerEvent extends LiveQuizEvent {
  const LiveQuizAnswerEvent({required this.questionId, required this.index});
  final String questionId;
  final int index;
  @override
  List<Object?> get props => [questionId, index];
}

class LiveQuizLeft extends LiveQuizEvent {
  const LiveQuizLeft();
}

// ------------------------------------------------------------------ Bloc

class LiveQuizBloc extends Bloc<LiveQuizEvent, LiveQuizState> {
  LiveQuizBloc({required this.quizId, WebSocketChannel? channel})
    : _channel =
          channel ??
          WebSocketChannel.connect(
            Uri.parse('ws://10.0.2.2:4000/ws/live/$quizId'),
          ),
      super(const LiveQuizLoading()) {
    on<LiveQuizStartedEvent>(_onStarted);
    on<LiveQuizLeft>(_onLeft);
  }

  final String quizId;
  final WebSocketChannel _channel;
  StreamSubscription<dynamic>? _subscription;

  Emitter<LiveQuizState>? _emit;

  void startLive() {
    _subscription ??= _channel.stream.listen((raw) {
      final emit = _emit;
      if (emit == null) return;
      final msg = LiveMessage.fromJson(raw as Map<String, dynamic>);
      if (msg.type == 'start') {
        final current = state;
        emit(
          LiveQuizConnected(
            quizId: quizId,
            deadlineAt: msg.deadlineAt!,
            questions:
                msg.questions ??
                (current is LiveQuizConnected ? current.questions : const []),
          ),
        );
      } else if (msg.type == 'answer') {
        if (msg.studentId != null &&
            msg.questionId != null &&
            msg.selectedIndex != null) {
          emit(
            LiveQuizSubmission(
              studentId: msg.studentId!,
              questionId: msg.questionId!,
              selectedIndex: msg.selectedIndex!,
            ),
          );
        }
      } else if (msg.type == 'end') {
        emit(const LiveQuizEnded());
      }
    });
  }

  Future<void> sendAnswer(String questionId, int index) async {
    try {
      _channel.sink.add(<String, dynamic>{
        'type': 'answer',
        'questionId': questionId,
        'selectedIndex': index,
      });
    } catch (_) {
      // Socket fermé (serveur basculé) : l'UI le montre via l'état.
    }
  }

  void _onStarted(LiveQuizStartedEvent event, Emitter<LiveQuizState> emit) {
    _emit = emit;
    startLive();
  }

  Future<void> _onLeft(LiveQuizLeft event, Emitter<LiveQuizState> emit) async {
    await _subscription?.cancel();
    _subscription = null;
    await _channel.sink.close();
    emit(const LiveQuizEnded());
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    await _channel.sink.close();
    return super.close();
  }
}

/// Message WS reçu (covers server → student broadcast).
class LiveMessage extends Equatable {
  const LiveMessage({
    required this.type,
    this.deadlineAt,
    this.questions,
    this.studentId,
    this.questionId,
    this.selectedIndex,
  });

  final String type; // start | answer | end
  final DateTime? deadlineAt;
  final List<QuizQuestion>? questions;
  final String? studentId;
  final String? questionId;
  final int? selectedIndex;

  factory LiveMessage.fromJson(Map<String, dynamic> json) => LiveMessage(
    type: json['type'] as String,
    deadlineAt: json['deadlineAt'] == null
        ? null
        : DateTime.parse(json['deadlineAt'] as String),
    questions: (json['questions'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(QuizQuestion.fromJson)
        .toList(),
    studentId: json['studentId'] as String?,
    questionId: json['questionId'] as String?,
    selectedIndex: (json['selectedIndex'] as num?)?.toInt(),
  );

  @override
  List<Object?> get props => [
    type,
    deadlineAt,
    questions,
    studentId,
    questionId,
    selectedIndex,
  ];
}
