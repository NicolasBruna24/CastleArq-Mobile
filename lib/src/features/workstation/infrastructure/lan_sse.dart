part of 'lan_client.dart';

enum _Frame { header, jsonError, size, data, cr, lf, endCr, endLf, done }

/// Conserva como máximo una trama sin decodificar y el texto del turno.
/// El delimitador LF LF nunca aparece dentro de un punto de código UTF-8.
final class _TurnDecoder {
  _TurnDecoder(this.operation, this.before, this.maxTokens, this.emit);

  final String operation;
  final int before, maxTokens;
  final void Function(RemoteEvent) emit;
  final _buffer = Uint8List(32768);
  final _reply = StringBuffer();
  _Frame _state = _Frame.header;
  int _used = 0, _remaining = 0, _total = 0, _sequence = 0;
  bool _started = false;
  int? _tokens;
  String? _error;

  void add(Uint8List fragment) {
    try {
      for (final byte in fragment) {
        switch (_state) {
          case _Frame.header:
            if (_used >= 8192) throw const LanException(LanFailure.tooLarge);
            _buffer[_used++] = byte;
            if (_used >= 4 &&
                byte == 10 &&
                _buffer[_used - 2] == 13 &&
                _buffer[_used - 3] == 10 &&
                _buffer[_used - 4] == 13) {
              final (status, headers) = _head(_buffer, _used - 4);
              if (status != 200) {
                _state = _Frame.jsonError;
                continue;
              }
              if (headers['content-type'] !=
                      'text/event-stream; charset=utf-8' ||
                  headers['transfer-encoding'] != 'chunked' ||
                  headers.containsKey('content-length')) {
                throw _protocol;
              }
              _used = 0;
              _state = _Frame.size;
            }
          case _Frame.jsonError:
            if (_used >= 8192 + 4096) {
              throw const LanException(LanFailure.tooLarge);
            }
            _buffer[_used++] = byte;
          case _Frame.size:
            _size(byte);
          case _Frame.data:
            if (_tokens != null || _error != null) throw _protocol;
            if (_used >= _buffer.length || ++_total > 1024 * 1024) {
              throw const LanException(LanFailure.tooLarge);
            }
            _buffer[_used++] = byte;
            if (byte == 10 && _used >= 2 && _buffer[_used - 2] == 10) _event();
            if (--_remaining == 0) _state = _Frame.cr;
          case _Frame.cr:
            if (byte != 13) throw _protocol;
            _state = _Frame.lf;
          case _Frame.lf:
            if (byte != 10) throw _protocol;
            _state = _Frame.size;
          case _Frame.endCr:
            if (byte != 13) throw _protocol;
            _state = _Frame.endLf;
          case _Frame.endLf:
            if (byte != 10) throw _protocol;
            _state = _Frame.done;
          case _Frame.done:
            throw _protocol;
        }
      }
    } on FormatException {
      throw _protocol;
    }
  }

  int _digits = 0;
  bool _sizeCr = false;
  void _size(int byte) {
    if (_sizeCr) {
      if (byte != 10) throw _protocol;
      _state = _remaining == 0 ? _Frame.endCr : _Frame.data;
      _sizeCr = false;
      _digits = 0;
    } else if (byte == 13 && _digits != 0) {
      _sizeCr = true;
    } else {
      if (++_digits > 6 || (_digits > 1 && _remaining == 0)) throw _protocol;
      final digit = switch (byte) {
        >= 48 && <= 57 => byte - 48,
        >= 65 && <= 70 => byte - 55,
        >= 97 && <= 102 => byte - 87,
        _ => throw _protocol,
      };
      _remaining = 16 * _remaining + digit;
      if (_remaining + _total > 1024 * 1024) {
        throw const LanException(LanFailure.tooLarge);
      }
    }
  }

  void _event() {
    final text = utf8.decode(Uint8List.sublistView(_buffer, 0, _used - 2));
    if (_buffer[0] != 101 || text.contains('\r')) throw _protocol;
    _used = 0;
    final lines = text.split('\n');
    if (lines.length != 2 || !lines[1].startsWith('data: ')) throw _protocol;
    final data = _jsonObject(lines[1].substring(6));
    if (data['operation_id'] != operation) throw _protocol;
    if (!_started && lines.first != 'event: start') throw _protocol;
    switch (lines.first) {
      case 'event: start':
        _fields(data, {'operation_id', 'turn_count_before'});
        if (_started ||
            data['turn_count_before'] is! int ||
            data['turn_count_before'] != before) {
          throw _protocol;
        }
        _started = true;
        emit(TurnStarted(operation));
      case 'event: delta':
        _fields(data, {'operation_id', 'seq', 'text', 'provisional'});
        final delta = data['text'];
        if (data['seq'] is! int ||
            data['seq'] != ++_sequence ||
            data['provisional'] != true ||
            delta is! String ||
            delta.isEmpty ||
            !_validText(delta, 4096)) {
          throw _protocol;
        }
        if (_total > 1024 * 1024 - 1024) {
          throw const LanException(LanFailure.tooLarge);
        }
        _reply.write(delta);
        emit(ProvisionalDelta(operation, delta));
      case 'event: commit':
        _fields(data, {
          'operation_id',
          'turn_count',
          'last_seq',
          'finish_reason',
          'generated_tokens',
        });
        final tokens = data['generated_tokens'];
        if (data['turn_count'] is! int ||
            data['turn_count'] != before + 1 ||
            data['last_seq'] is! int ||
            data['last_seq'] != _sequence ||
            _sequence == 0 ||
            _reply.toString().trim().isEmpty ||
            data['finish_reason'] != 'stop' ||
            tokens is! int ||
            tokens < 1 ||
            tokens > maxTokens) {
          throw _protocol;
        }
        _tokens = tokens;
      case 'event: error':
        _fields(data, {'operation_id', 'error_code', 'committed'});
        if (data['committed'] != false || data['error_code'] is! String) {
          throw _protocol;
        }
        _error = data['error_code'] as String;
      default:
        throw _protocol;
    }
  }

  TurnConfirmed finish() {
    if (_state == _Frame.jsonError) {
      _response(_Route.turn, Uint8List.sublistView(_buffer, 0, _used), 2);
      throw _protocol;
    }
    if (_state != _Frame.done || _used != 0) {
      throw const LanException(LanFailure.disconnected);
    }
    if (_error != null) {
      throw TurnError(
        cancelled: _error == 'CANCELLED',
        uncertain: _error == 'CLEANUP_UNCONFIRMED',
      );
    }
    if (_tokens == null) throw _protocol;
    return TurnConfirmed(operation, _reply.toString(), before + 1, _tokens!);
  }
}

final class TurnError implements Exception {
  const TurnError({required this.cancelled, required this.uncertain});
  final bool cancelled, uncertain;
}

bool _validText(String text, int maxBytes) {
  if (text.length > maxBytes) return false;
  final bytes = utf8.encode(text);
  // El prefijo conserva U+FEFF cuando pertenece al texto de un delta.
  return bytes.length <= maxBytes && utf8.decode([32, ...bytes]) == ' $text';
}
