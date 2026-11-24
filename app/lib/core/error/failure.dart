/// F3 — Les échecs réseau/metier sont mappés UNE SEULE FOIS, à la frontière des donnees
/// (data layer), vers ces objets. Le domaine n'importe ni Flutter ni Dio :
/// il ne connait que Failure et Result.
///
/// Choice du projet : `Result<T>` avec `Failure` (equivalent d'Either en plus simple a
/// expliquer a la soutenance). Le presentation layer (blocs) doit traiter chaque branche.
library;

import 'package:equatable/equatable.dart';

/// Type d'echec — chaque cas correspond a une decision de conception defenssable.
enum FailureType {
  /// Pas de reseau (hors ligne, timeout, DNS).
  network,

  /// 401 — access token expire : le repository doit tenter un refresh puis rejouer.
  unauthorized,

  /// 403 — autorisation objet/refusee par le serveur (A7).
  forbidden,

  /// 404 — ressource absente ou non visible par cet utilisateur.
  notFound,

  /// 409 — conflit (ex: tentative deja effectuee, R3).
  conflict,

  /// 422 — validation cote serveur : `fieldErrors` est renseigne (F10).
  validation,

  /// 410 — ressource expiree (quiz clos, tentative hors delai).
  gone,

  /// 429 — rate limit.
  rateLimited,

  /// 5xx ou erreur inattendue.
  server,

  /// Erreur locale (storage securise inaccessible, parsing...).
  local,
}

/// Erreur de champ renvoyee par l'API au format { error: { details: [...] } } (A5).
class FieldError extends Equatable {
  const FieldError({required this.field, required this.message});

  /// Champ concerne, ex: "body.email" -> ramene a "email" par le mapping.
  final String field;
  final String message;

  /// Nom du champ sans prefixe de source ("body." | "query." | "params.").
  String get name {
    final idx = field.indexOf('.');
    return idx == -1 ? field : field.substring(idx + 1);
  }

  @override
  List<Object?> get props => [field, message];
}

class Failure extends Equatable {
  const Failure({
    required this.type,
    required this.message,
    this.fieldErrors = const [],
    this.statusCode,
  });

  final FailureType type;
  final String message;
  final List<FieldError> fieldErrors;
  final int? statusCode;

  bool get isRetryable =>
      type == FailureType.network || type == FailureType.server;

  @override
  List<Object?> get props => [type, message, fieldErrors, statusCode];
}

/// Resultat d'un use case / repository : toujours l'une des deux branches.
sealed class Result<T> extends Equatable {
  const Result();

  R fold<R>(
    R Function(Failure failure) onFailure,
    R Function(T value) onSuccess,
  );

  bool get isSuccess => this is Success<T>;
  bool get isFailure => this is Err<T>;

  T? get valueOrNull => switch (this) {
    Success<T>(:final value) => value,
    Err<T>() => null,
  };

  Failure? get failureOrNull => switch (this) {
    Err<T>(:final failure) => failure,
    Success<T>() => null,
  };

  @override
  List<Object?> get props => [];
}

final class Success<T> extends Result<T> {
  const Success(this.value);
  final T value;

  @override
  R fold<R>(
    R Function(Failure failure) onFailure,
    R Function(T value) onSuccess,
  ) => onSuccess(value);

  @override
  List<Object?> get props => [value];
}

final class Err<T> extends Result<T> {
  const Err(this.failure);
  final Failure failure;

  @override
  R fold<R>(
    R Function(Failure failure) onFailure,
    R Function(T value) onSuccess,
  ) => onFailure(failure);

  @override
  List<Object?> get props => [failure];
}
