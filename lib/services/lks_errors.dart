import 'package:dio/dio.dart';
import '../l10n/l10n.dart';

class BmstuAuthException implements Exception {
  final String message;
  BmstuAuthException([String? message]) : message = message ?? tr('Сессия устарела или требуется повторная авторизация');
  @override
  String toString() => message;
}

// Transport-level failure (no network, timeout, server down) as opposed to bad credentials
class BmstuNetworkException implements Exception {
  final String message;
  BmstuNetworkException(this.message);

  factory BmstuNetworkException.fromDio(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return BmstuNetworkException(tr('Сервер МГТУ не отвечает. Попробуйте позже'));
      case DioExceptionType.badCertificate:
        return BmstuNetworkException(tr('Не удалось установить защищённое соединение с сервером МГТУ'));
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode;
        return BmstuNetworkException(tr('Сервер МГТУ временно недоступен{0}', [code != null ? tr(' (код {0})', [code]) : '']));
      case DioExceptionType.cancel:
        return BmstuNetworkException(tr('Запрос к серверу МГТУ был отменён'));
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        return BmstuNetworkException(tr('Нет подключения к серверу МГТУ. Проверьте интернет'));
    }
  }

  @override
  String toString() => message;
}
