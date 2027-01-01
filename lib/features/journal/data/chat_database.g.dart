// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'chat_database.dart';

// ignore_for_file: type=lint
class $MessagesTable extends Messages with TableInfo<$MessagesTable, Message> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _localIdMeta = const VerificationMeta(
    'localId',
  );
  @override
  late final GeneratedColumn<String> localId = GeneratedColumn<String>(
    'local_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _serverIdMeta = const VerificationMeta(
    'serverId',
  );
  @override
  late final GeneratedColumn<int> serverId = GeneratedColumn<int>(
    'server_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _revMeta = const VerificationMeta('rev');
  @override
  late final GeneratedColumn<int> rev = GeneratedColumn<int>(
    'rev',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _authorIdMeta = const VerificationMeta(
    'authorId',
  );
  @override
  late final GeneratedColumn<int> authorId = GeneratedColumn<int>(
    'author_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hiddenMeta = const VerificationMeta('hidden');
  @override
  late final GeneratedColumn<bool> hidden = GeneratedColumn<bool>(
    'hidden',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("hidden" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sendErrorMeta = const VerificationMeta(
    'sendError',
  );
  @override
  late final GeneratedColumn<String> sendError = GeneratedColumn<String>(
    'send_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    localId,
    serverId,
    rev,
    authorId,
    createdAt,
    body,
    hidden,
    sendError,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<Message> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('local_id')) {
      context.handle(
        _localIdMeta,
        localId.isAcceptableOrUnknown(data['local_id']!, _localIdMeta),
      );
    } else if (isInserting) {
      context.missing(_localIdMeta);
    }
    if (data.containsKey('server_id')) {
      context.handle(
        _serverIdMeta,
        serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta),
      );
    }
    if (data.containsKey('rev')) {
      context.handle(
        _revMeta,
        rev.isAcceptableOrUnknown(data['rev']!, _revMeta),
      );
    }
    if (data.containsKey('author_id')) {
      context.handle(
        _authorIdMeta,
        authorId.isAcceptableOrUnknown(data['author_id']!, _authorIdMeta),
      );
    } else if (isInserting) {
      context.missing(_authorIdMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('hidden')) {
      context.handle(
        _hiddenMeta,
        hidden.isAcceptableOrUnknown(data['hidden']!, _hiddenMeta),
      );
    }
    if (data.containsKey('send_error')) {
      context.handle(
        _sendErrorMeta,
        sendError.isAcceptableOrUnknown(data['send_error']!, _sendErrorMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {localId};
  @override
  Message map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Message(
      localId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_id'],
      )!,
      serverId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_id'],
      ),
      rev: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rev'],
      )!,
      authorId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}author_id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      hidden: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}hidden'],
      )!,
      sendError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}send_error'],
      ),
    );
  }

  @override
  $MessagesTable createAlias(String alias) {
    return $MessagesTable(attachedDatabase, alias);
  }
}

class Message extends DataClass implements Insertable<Message> {
  final String localId;
  final int? serverId;
  final int rev;
  final int authorId;

  /// In milliseconds since 1970.
  final int createdAt;

  /// The message as JSON, in the server's format.
  final String body;

  /// Deleted here, while the server doesn't know yet.
  final bool hidden;
  final String? sendError;
  const Message({
    required this.localId,
    this.serverId,
    required this.rev,
    required this.authorId,
    required this.createdAt,
    required this.body,
    required this.hidden,
    this.sendError,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['local_id'] = Variable<String>(localId);
    if (!nullToAbsent || serverId != null) {
      map['server_id'] = Variable<int>(serverId);
    }
    map['rev'] = Variable<int>(rev);
    map['author_id'] = Variable<int>(authorId);
    map['created_at'] = Variable<int>(createdAt);
    map['body'] = Variable<String>(body);
    map['hidden'] = Variable<bool>(hidden);
    if (!nullToAbsent || sendError != null) {
      map['send_error'] = Variable<String>(sendError);
    }
    return map;
  }

  MessagesCompanion toCompanion(bool nullToAbsent) {
    return MessagesCompanion(
      localId: Value(localId),
      serverId: serverId == null && nullToAbsent
          ? const Value.absent()
          : Value(serverId),
      rev: Value(rev),
      authorId: Value(authorId),
      createdAt: Value(createdAt),
      body: Value(body),
      hidden: Value(hidden),
      sendError: sendError == null && nullToAbsent
          ? const Value.absent()
          : Value(sendError),
    );
  }

  factory Message.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Message(
      localId: serializer.fromJson<String>(json['localId']),
      serverId: serializer.fromJson<int?>(json['serverId']),
      rev: serializer.fromJson<int>(json['rev']),
      authorId: serializer.fromJson<int>(json['authorId']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      body: serializer.fromJson<String>(json['body']),
      hidden: serializer.fromJson<bool>(json['hidden']),
      sendError: serializer.fromJson<String?>(json['sendError']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'localId': serializer.toJson<String>(localId),
      'serverId': serializer.toJson<int?>(serverId),
      'rev': serializer.toJson<int>(rev),
      'authorId': serializer.toJson<int>(authorId),
      'createdAt': serializer.toJson<int>(createdAt),
      'body': serializer.toJson<String>(body),
      'hidden': serializer.toJson<bool>(hidden),
      'sendError': serializer.toJson<String?>(sendError),
    };
  }

  Message copyWith({
    String? localId,
    Value<int?> serverId = const Value.absent(),
    int? rev,
    int? authorId,
    int? createdAt,
    String? body,
    bool? hidden,
    Value<String?> sendError = const Value.absent(),
  }) => Message(
    localId: localId ?? this.localId,
    serverId: serverId.present ? serverId.value : this.serverId,
    rev: rev ?? this.rev,
    authorId: authorId ?? this.authorId,
    createdAt: createdAt ?? this.createdAt,
    body: body ?? this.body,
    hidden: hidden ?? this.hidden,
    sendError: sendError.present ? sendError.value : this.sendError,
  );
  Message copyWithCompanion(MessagesCompanion data) {
    return Message(
      localId: data.localId.present ? data.localId.value : this.localId,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      rev: data.rev.present ? data.rev.value : this.rev,
      authorId: data.authorId.present ? data.authorId.value : this.authorId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      body: data.body.present ? data.body.value : this.body,
      hidden: data.hidden.present ? data.hidden.value : this.hidden,
      sendError: data.sendError.present ? data.sendError.value : this.sendError,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Message(')
          ..write('localId: $localId, ')
          ..write('serverId: $serverId, ')
          ..write('rev: $rev, ')
          ..write('authorId: $authorId, ')
          ..write('createdAt: $createdAt, ')
          ..write('body: $body, ')
          ..write('hidden: $hidden, ')
          ..write('sendError: $sendError')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    localId,
    serverId,
    rev,
    authorId,
    createdAt,
    body,
    hidden,
    sendError,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Message &&
          other.localId == this.localId &&
          other.serverId == this.serverId &&
          other.rev == this.rev &&
          other.authorId == this.authorId &&
          other.createdAt == this.createdAt &&
          other.body == this.body &&
          other.hidden == this.hidden &&
          other.sendError == this.sendError);
}

class MessagesCompanion extends UpdateCompanion<Message> {
  final Value<String> localId;
  final Value<int?> serverId;
  final Value<int> rev;
  final Value<int> authorId;
  final Value<int> createdAt;
  final Value<String> body;
  final Value<bool> hidden;
  final Value<String?> sendError;
  final Value<int> rowid;
  const MessagesCompanion({
    this.localId = const Value.absent(),
    this.serverId = const Value.absent(),
    this.rev = const Value.absent(),
    this.authorId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.body = const Value.absent(),
    this.hidden = const Value.absent(),
    this.sendError = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MessagesCompanion.insert({
    required String localId,
    this.serverId = const Value.absent(),
    this.rev = const Value.absent(),
    required int authorId,
    required int createdAt,
    required String body,
    this.hidden = const Value.absent(),
    this.sendError = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : localId = Value(localId),
       authorId = Value(authorId),
       createdAt = Value(createdAt),
       body = Value(body);
  static Insertable<Message> custom({
    Expression<String>? localId,
    Expression<int>? serverId,
    Expression<int>? rev,
    Expression<int>? authorId,
    Expression<int>? createdAt,
    Expression<String>? body,
    Expression<bool>? hidden,
    Expression<String>? sendError,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (localId != null) 'local_id': localId,
      if (serverId != null) 'server_id': serverId,
      if (rev != null) 'rev': rev,
      if (authorId != null) 'author_id': authorId,
      if (createdAt != null) 'created_at': createdAt,
      if (body != null) 'body': body,
      if (hidden != null) 'hidden': hidden,
      if (sendError != null) 'send_error': sendError,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MessagesCompanion copyWith({
    Value<String>? localId,
    Value<int?>? serverId,
    Value<int>? rev,
    Value<int>? authorId,
    Value<int>? createdAt,
    Value<String>? body,
    Value<bool>? hidden,
    Value<String?>? sendError,
    Value<int>? rowid,
  }) {
    return MessagesCompanion(
      localId: localId ?? this.localId,
      serverId: serverId ?? this.serverId,
      rev: rev ?? this.rev,
      authorId: authorId ?? this.authorId,
      createdAt: createdAt ?? this.createdAt,
      body: body ?? this.body,
      hidden: hidden ?? this.hidden,
      sendError: sendError ?? this.sendError,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (localId.present) {
      map['local_id'] = Variable<String>(localId.value);
    }
    if (serverId.present) {
      map['server_id'] = Variable<int>(serverId.value);
    }
    if (rev.present) {
      map['rev'] = Variable<int>(rev.value);
    }
    if (authorId.present) {
      map['author_id'] = Variable<int>(authorId.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (hidden.present) {
      map['hidden'] = Variable<bool>(hidden.value);
    }
    if (sendError.present) {
      map['send_error'] = Variable<String>(sendError.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessagesCompanion(')
          ..write('localId: $localId, ')
          ..write('serverId: $serverId, ')
          ..write('rev: $rev, ')
          ..write('authorId: $authorId, ')
          ..write('createdAt: $createdAt, ')
          ..write('body: $body, ')
          ..write('hidden: $hidden, ')
          ..write('sendError: $sendError, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OutboxTable extends Outbox with TableInfo<$OutboxTable, OutboxItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _localIdMeta = const VerificationMeta(
    'localId',
  );
  @override
  late final GeneratedColumn<String> localId = GeneratedColumn<String>(
    'local_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startedMeta = const VerificationMeta(
    'started',
  );
  @override
  late final GeneratedColumn<bool> started = GeneratedColumn<bool>(
    'started',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("started" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _failedMeta = const VerificationMeta('failed');
  @override
  late final GeneratedColumn<bool> failed = GeneratedColumn<bool>(
    'failed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("failed" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    localId,
    kind,
    payload,
    started,
    failed,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<OutboxItem> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('local_id')) {
      context.handle(
        _localIdMeta,
        localId.isAcceptableOrUnknown(data['local_id']!, _localIdMeta),
      );
    } else if (isInserting) {
      context.missing(_localIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('started')) {
      context.handle(
        _startedMeta,
        started.isAcceptableOrUnknown(data['started']!, _startedMeta),
      );
    }
    if (data.containsKey('failed')) {
      context.handle(
        _failedMeta,
        failed.isAcceptableOrUnknown(data['failed']!, _failedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  OutboxItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OutboxItem(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      localId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      started: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}started'],
      )!,
      failed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}failed'],
      )!,
    );
  }

  @override
  $OutboxTable createAlias(String alias) {
    return $OutboxTable(attachedDatabase, alias);
  }
}

class OutboxItem extends DataClass implements Insertable<OutboxItem> {
  final int id;
  final String localId;
  final String kind;
  final String payload;

  /// The server may have received it, even if no answer arrived.
  final bool started;

  /// Refused by the server. It waits for the user to try again.
  final bool failed;
  const OutboxItem({
    required this.id,
    required this.localId,
    required this.kind,
    required this.payload,
    required this.started,
    required this.failed,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['local_id'] = Variable<String>(localId);
    map['kind'] = Variable<String>(kind);
    map['payload'] = Variable<String>(payload);
    map['started'] = Variable<bool>(started);
    map['failed'] = Variable<bool>(failed);
    return map;
  }

  OutboxCompanion toCompanion(bool nullToAbsent) {
    return OutboxCompanion(
      id: Value(id),
      localId: Value(localId),
      kind: Value(kind),
      payload: Value(payload),
      started: Value(started),
      failed: Value(failed),
    );
  }

  factory OutboxItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OutboxItem(
      id: serializer.fromJson<int>(json['id']),
      localId: serializer.fromJson<String>(json['localId']),
      kind: serializer.fromJson<String>(json['kind']),
      payload: serializer.fromJson<String>(json['payload']),
      started: serializer.fromJson<bool>(json['started']),
      failed: serializer.fromJson<bool>(json['failed']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'localId': serializer.toJson<String>(localId),
      'kind': serializer.toJson<String>(kind),
      'payload': serializer.toJson<String>(payload),
      'started': serializer.toJson<bool>(started),
      'failed': serializer.toJson<bool>(failed),
    };
  }

  OutboxItem copyWith({
    int? id,
    String? localId,
    String? kind,
    String? payload,
    bool? started,
    bool? failed,
  }) => OutboxItem(
    id: id ?? this.id,
    localId: localId ?? this.localId,
    kind: kind ?? this.kind,
    payload: payload ?? this.payload,
    started: started ?? this.started,
    failed: failed ?? this.failed,
  );
  OutboxItem copyWithCompanion(OutboxCompanion data) {
    return OutboxItem(
      id: data.id.present ? data.id.value : this.id,
      localId: data.localId.present ? data.localId.value : this.localId,
      kind: data.kind.present ? data.kind.value : this.kind,
      payload: data.payload.present ? data.payload.value : this.payload,
      started: data.started.present ? data.started.value : this.started,
      failed: data.failed.present ? data.failed.value : this.failed,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OutboxItem(')
          ..write('id: $id, ')
          ..write('localId: $localId, ')
          ..write('kind: $kind, ')
          ..write('payload: $payload, ')
          ..write('started: $started, ')
          ..write('failed: $failed')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, localId, kind, payload, started, failed);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OutboxItem &&
          other.id == this.id &&
          other.localId == this.localId &&
          other.kind == this.kind &&
          other.payload == this.payload &&
          other.started == this.started &&
          other.failed == this.failed);
}

class OutboxCompanion extends UpdateCompanion<OutboxItem> {
  final Value<int> id;
  final Value<String> localId;
  final Value<String> kind;
  final Value<String> payload;
  final Value<bool> started;
  final Value<bool> failed;
  const OutboxCompanion({
    this.id = const Value.absent(),
    this.localId = const Value.absent(),
    this.kind = const Value.absent(),
    this.payload = const Value.absent(),
    this.started = const Value.absent(),
    this.failed = const Value.absent(),
  });
  OutboxCompanion.insert({
    this.id = const Value.absent(),
    required String localId,
    required String kind,
    required String payload,
    this.started = const Value.absent(),
    this.failed = const Value.absent(),
  }) : localId = Value(localId),
       kind = Value(kind),
       payload = Value(payload);
  static Insertable<OutboxItem> custom({
    Expression<int>? id,
    Expression<String>? localId,
    Expression<String>? kind,
    Expression<String>? payload,
    Expression<bool>? started,
    Expression<bool>? failed,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (localId != null) 'local_id': localId,
      if (kind != null) 'kind': kind,
      if (payload != null) 'payload': payload,
      if (started != null) 'started': started,
      if (failed != null) 'failed': failed,
    });
  }

  OutboxCompanion copyWith({
    Value<int>? id,
    Value<String>? localId,
    Value<String>? kind,
    Value<String>? payload,
    Value<bool>? started,
    Value<bool>? failed,
  }) {
    return OutboxCompanion(
      id: id ?? this.id,
      localId: localId ?? this.localId,
      kind: kind ?? this.kind,
      payload: payload ?? this.payload,
      started: started ?? this.started,
      failed: failed ?? this.failed,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (localId.present) {
      map['local_id'] = Variable<String>(localId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (started.present) {
      map['started'] = Variable<bool>(started.value);
    }
    if (failed.present) {
      map['failed'] = Variable<bool>(failed.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OutboxCompanion(')
          ..write('id: $id, ')
          ..write('localId: $localId, ')
          ..write('kind: $kind, ')
          ..write('payload: $payload, ')
          ..write('started: $started, ')
          ..write('failed: $failed')
          ..write(')'))
        .toString();
  }
}

class $FilesTable extends Files with TableInfo<$FilesTable, StoredFile> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bytesMeta = const VerificationMeta('bytes');
  @override
  late final GeneratedColumn<Uint8List> bytes = GeneratedColumn<Uint8List>(
    'bytes',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sizeMeta = const VerificationMeta('size');
  @override
  late final GeneratedColumn<int> size = GeneratedColumn<int>(
    'size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _usedAtMeta = const VerificationMeta('usedAt');
  @override
  late final GeneratedColumn<int> usedAt = GeneratedColumn<int>(
    'used_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pinnedMeta = const VerificationMeta('pinned');
  @override
  late final GeneratedColumn<bool> pinned = GeneratedColumn<bool>(
    'pinned',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("pinned" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [key, bytes, size, usedAt, pinned];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'files';
  @override
  VerificationContext validateIntegrity(
    Insertable<StoredFile> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('bytes')) {
      context.handle(
        _bytesMeta,
        bytes.isAcceptableOrUnknown(data['bytes']!, _bytesMeta),
      );
    } else if (isInserting) {
      context.missing(_bytesMeta);
    }
    if (data.containsKey('size')) {
      context.handle(
        _sizeMeta,
        size.isAcceptableOrUnknown(data['size']!, _sizeMeta),
      );
    } else if (isInserting) {
      context.missing(_sizeMeta);
    }
    if (data.containsKey('used_at')) {
      context.handle(
        _usedAtMeta,
        usedAt.isAcceptableOrUnknown(data['used_at']!, _usedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_usedAtMeta);
    }
    if (data.containsKey('pinned')) {
      context.handle(
        _pinnedMeta,
        pinned.isAcceptableOrUnknown(data['pinned']!, _pinnedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  StoredFile map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoredFile(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      bytes: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}bytes'],
      )!,
      size: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}size'],
      )!,
      usedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}used_at'],
      )!,
      pinned: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}pinned'],
      )!,
    );
  }

  @override
  $FilesTable createAlias(String alias) {
    return $FilesTable(attachedDatabase, alias);
  }
}

class StoredFile extends DataClass implements Insertable<StoredFile> {
  final String key;
  final Uint8List bytes;
  final int size;
  final int usedAt;

  /// Not uploaded yet, so this is the only copy.
  final bool pinned;
  const StoredFile({
    required this.key,
    required this.bytes,
    required this.size,
    required this.usedAt,
    required this.pinned,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['bytes'] = Variable<Uint8List>(bytes);
    map['size'] = Variable<int>(size);
    map['used_at'] = Variable<int>(usedAt);
    map['pinned'] = Variable<bool>(pinned);
    return map;
  }

  FilesCompanion toCompanion(bool nullToAbsent) {
    return FilesCompanion(
      key: Value(key),
      bytes: Value(bytes),
      size: Value(size),
      usedAt: Value(usedAt),
      pinned: Value(pinned),
    );
  }

  factory StoredFile.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoredFile(
      key: serializer.fromJson<String>(json['key']),
      bytes: serializer.fromJson<Uint8List>(json['bytes']),
      size: serializer.fromJson<int>(json['size']),
      usedAt: serializer.fromJson<int>(json['usedAt']),
      pinned: serializer.fromJson<bool>(json['pinned']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'bytes': serializer.toJson<Uint8List>(bytes),
      'size': serializer.toJson<int>(size),
      'usedAt': serializer.toJson<int>(usedAt),
      'pinned': serializer.toJson<bool>(pinned),
    };
  }

  StoredFile copyWith({
    String? key,
    Uint8List? bytes,
    int? size,
    int? usedAt,
    bool? pinned,
  }) => StoredFile(
    key: key ?? this.key,
    bytes: bytes ?? this.bytes,
    size: size ?? this.size,
    usedAt: usedAt ?? this.usedAt,
    pinned: pinned ?? this.pinned,
  );
  StoredFile copyWithCompanion(FilesCompanion data) {
    return StoredFile(
      key: data.key.present ? data.key.value : this.key,
      bytes: data.bytes.present ? data.bytes.value : this.bytes,
      size: data.size.present ? data.size.value : this.size,
      usedAt: data.usedAt.present ? data.usedAt.value : this.usedAt,
      pinned: data.pinned.present ? data.pinned.value : this.pinned,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoredFile(')
          ..write('key: $key, ')
          ..write('bytes: $bytes, ')
          ..write('size: $size, ')
          ..write('usedAt: $usedAt, ')
          ..write('pinned: $pinned')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(key, $driftBlobEquality.hash(bytes), size, usedAt, pinned);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoredFile &&
          other.key == this.key &&
          $driftBlobEquality.equals(other.bytes, this.bytes) &&
          other.size == this.size &&
          other.usedAt == this.usedAt &&
          other.pinned == this.pinned);
}

class FilesCompanion extends UpdateCompanion<StoredFile> {
  final Value<String> key;
  final Value<Uint8List> bytes;
  final Value<int> size;
  final Value<int> usedAt;
  final Value<bool> pinned;
  final Value<int> rowid;
  const FilesCompanion({
    this.key = const Value.absent(),
    this.bytes = const Value.absent(),
    this.size = const Value.absent(),
    this.usedAt = const Value.absent(),
    this.pinned = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  FilesCompanion.insert({
    required String key,
    required Uint8List bytes,
    required int size,
    required int usedAt,
    this.pinned = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       bytes = Value(bytes),
       size = Value(size),
       usedAt = Value(usedAt);
  static Insertable<StoredFile> custom({
    Expression<String>? key,
    Expression<Uint8List>? bytes,
    Expression<int>? size,
    Expression<int>? usedAt,
    Expression<bool>? pinned,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (bytes != null) 'bytes': bytes,
      if (size != null) 'size': size,
      if (usedAt != null) 'used_at': usedAt,
      if (pinned != null) 'pinned': pinned,
      if (rowid != null) 'rowid': rowid,
    });
  }

  FilesCompanion copyWith({
    Value<String>? key,
    Value<Uint8List>? bytes,
    Value<int>? size,
    Value<int>? usedAt,
    Value<bool>? pinned,
    Value<int>? rowid,
  }) {
    return FilesCompanion(
      key: key ?? this.key,
      bytes: bytes ?? this.bytes,
      size: size ?? this.size,
      usedAt: usedAt ?? this.usedAt,
      pinned: pinned ?? this.pinned,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (bytes.present) {
      map['bytes'] = Variable<Uint8List>(bytes.value);
    }
    if (size.present) {
      map['size'] = Variable<int>(size.value);
    }
    if (usedAt.present) {
      map['used_at'] = Variable<int>(usedAt.value);
    }
    if (pinned.present) {
      map['pinned'] = Variable<bool>(pinned.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FilesCompanion(')
          ..write('key: $key, ')
          ..write('bytes: $bytes, ')
          ..write('size: $size, ')
          ..write('usedAt: $usedAt, ')
          ..write('pinned: $pinned, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SettingsTable extends Settings with TableInfo<$SettingsTable, Setting> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<Setting> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  Setting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Setting(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $SettingsTable createAlias(String alias) {
    return $SettingsTable(attachedDatabase, alias);
  }
}

class Setting extends DataClass implements Insertable<Setting> {
  final String key;
  final String value;
  const Setting({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SettingsCompanion toCompanion(bool nullToAbsent) {
    return SettingsCompanion(key: Value(key), value: Value(value));
  }

  factory Setting.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Setting(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  Setting copyWith({String? key, String? value}) =>
      Setting(key: key ?? this.key, value: value ?? this.value);
  Setting copyWithCompanion(SettingsCompanion data) {
    return Setting(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Setting(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Setting && other.key == this.key && other.value == this.value);
}

class SettingsCompanion extends UpdateCompanion<Setting> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<Setting> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SettingsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return SettingsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $NotePagesTable extends NotePages
    with TableInfo<$NotePagesTable, NoteRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $NotePagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _baseMeta = const VerificationMeta('base');
  @override
  late final GeneratedColumn<int> base = GeneratedColumn<int>(
    'base',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _baseContentMeta = const VerificationMeta(
    'baseContent',
  );
  @override
  late final GeneratedColumn<String> baseContent = GeneratedColumn<String>(
    'base_content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _basePropsMeta = const VerificationMeta(
    'baseProps',
  );
  @override
  late final GeneratedColumn<String> baseProps = GeneratedColumn<String>(
    'base_props',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _propsMeta = const VerificationMeta('props');
  @override
  late final GeneratedColumn<String> props = GeneratedColumn<String>(
    'props',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  @override
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
    'seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _stepMeta = const VerificationMeta('step');
  @override
  late final GeneratedColumn<String> step = GeneratedColumn<String>(
    'step',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _sendErrorMeta = const VerificationMeta(
    'sendError',
  );
  @override
  late final GeneratedColumn<String> sendError = GeneratedColumn<String>(
    'send_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<int> createdBy = GeneratedColumn<int>(
    'created_by',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedByMeta = const VerificationMeta(
    'updatedBy',
  );
  @override
  late final GeneratedColumn<int> updatedBy = GeneratedColumn<int>(
    'updated_by',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    base,
    baseContent,
    baseProps,
    content,
    props,
    seq,
    step,
    sendError,
    createdBy,
    createdAt,
    updatedBy,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'note_pages';
  @override
  VerificationContext validateIntegrity(
    Insertable<NoteRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('base')) {
      context.handle(
        _baseMeta,
        base.isAcceptableOrUnknown(data['base']!, _baseMeta),
      );
    }
    if (data.containsKey('base_content')) {
      context.handle(
        _baseContentMeta,
        baseContent.isAcceptableOrUnknown(
          data['base_content']!,
          _baseContentMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_baseContentMeta);
    }
    if (data.containsKey('base_props')) {
      context.handle(
        _basePropsMeta,
        baseProps.isAcceptableOrUnknown(data['base_props']!, _basePropsMeta),
      );
    } else if (isInserting) {
      context.missing(_basePropsMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('props')) {
      context.handle(
        _propsMeta,
        props.isAcceptableOrUnknown(data['props']!, _propsMeta),
      );
    } else if (isInserting) {
      context.missing(_propsMeta);
    }
    if (data.containsKey('seq')) {
      context.handle(
        _seqMeta,
        seq.isAcceptableOrUnknown(data['seq']!, _seqMeta),
      );
    }
    if (data.containsKey('step')) {
      context.handle(
        _stepMeta,
        step.isAcceptableOrUnknown(data['step']!, _stepMeta),
      );
    }
    if (data.containsKey('send_error')) {
      context.handle(
        _sendErrorMeta,
        sendError.isAcceptableOrUnknown(data['send_error']!, _sendErrorMeta),
      );
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_by')) {
      context.handle(
        _updatedByMeta,
        updatedBy.isAcceptableOrUnknown(data['updated_by']!, _updatedByMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  NoteRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return NoteRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      base: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}base'],
      )!,
      baseContent: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}base_content'],
      )!,
      baseProps: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}base_props'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      props: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}props'],
      )!,
      seq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seq'],
      )!,
      step: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}step'],
      )!,
      sendError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}send_error'],
      ),
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_by'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedBy: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_by'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $NotePagesTable createAlias(String alias) {
    return $NotePagesTable(attachedDatabase, alias);
  }
}

class NoteRow extends DataClass implements Insertable<NoteRow> {
  final String id;

  /// The page's last change the server sent, and the page after it.
  /// 0 while the server doesn't know the page.
  final int base;
  final String baseContent;
  final String baseProps;

  /// The page with the changes that still wait in the outbox. This is shown.
  final String content;
  final String props;

  /// Rises with every change of [content]. [step] is the last one.
  final int seq;
  final String step;
  final String? sendError;
  final int? createdBy;
  final int createdAt;
  final int? updatedBy;
  final int updatedAt;
  const NoteRow({
    required this.id,
    required this.base,
    required this.baseContent,
    required this.baseProps,
    required this.content,
    required this.props,
    required this.seq,
    required this.step,
    this.sendError,
    this.createdBy,
    required this.createdAt,
    this.updatedBy,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['base'] = Variable<int>(base);
    map['base_content'] = Variable<String>(baseContent);
    map['base_props'] = Variable<String>(baseProps);
    map['content'] = Variable<String>(content);
    map['props'] = Variable<String>(props);
    map['seq'] = Variable<int>(seq);
    map['step'] = Variable<String>(step);
    if (!nullToAbsent || sendError != null) {
      map['send_error'] = Variable<String>(sendError);
    }
    if (!nullToAbsent || createdBy != null) {
      map['created_by'] = Variable<int>(createdBy);
    }
    map['created_at'] = Variable<int>(createdAt);
    if (!nullToAbsent || updatedBy != null) {
      map['updated_by'] = Variable<int>(updatedBy);
    }
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  NotePagesCompanion toCompanion(bool nullToAbsent) {
    return NotePagesCompanion(
      id: Value(id),
      base: Value(base),
      baseContent: Value(baseContent),
      baseProps: Value(baseProps),
      content: Value(content),
      props: Value(props),
      seq: Value(seq),
      step: Value(step),
      sendError: sendError == null && nullToAbsent
          ? const Value.absent()
          : Value(sendError),
      createdBy: createdBy == null && nullToAbsent
          ? const Value.absent()
          : Value(createdBy),
      createdAt: Value(createdAt),
      updatedBy: updatedBy == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedBy),
      updatedAt: Value(updatedAt),
    );
  }

  factory NoteRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return NoteRow(
      id: serializer.fromJson<String>(json['id']),
      base: serializer.fromJson<int>(json['base']),
      baseContent: serializer.fromJson<String>(json['baseContent']),
      baseProps: serializer.fromJson<String>(json['baseProps']),
      content: serializer.fromJson<String>(json['content']),
      props: serializer.fromJson<String>(json['props']),
      seq: serializer.fromJson<int>(json['seq']),
      step: serializer.fromJson<String>(json['step']),
      sendError: serializer.fromJson<String?>(json['sendError']),
      createdBy: serializer.fromJson<int?>(json['createdBy']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedBy: serializer.fromJson<int?>(json['updatedBy']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'base': serializer.toJson<int>(base),
      'baseContent': serializer.toJson<String>(baseContent),
      'baseProps': serializer.toJson<String>(baseProps),
      'content': serializer.toJson<String>(content),
      'props': serializer.toJson<String>(props),
      'seq': serializer.toJson<int>(seq),
      'step': serializer.toJson<String>(step),
      'sendError': serializer.toJson<String?>(sendError),
      'createdBy': serializer.toJson<int?>(createdBy),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedBy': serializer.toJson<int?>(updatedBy),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  NoteRow copyWith({
    String? id,
    int? base,
    String? baseContent,
    String? baseProps,
    String? content,
    String? props,
    int? seq,
    String? step,
    Value<String?> sendError = const Value.absent(),
    Value<int?> createdBy = const Value.absent(),
    int? createdAt,
    Value<int?> updatedBy = const Value.absent(),
    int? updatedAt,
  }) => NoteRow(
    id: id ?? this.id,
    base: base ?? this.base,
    baseContent: baseContent ?? this.baseContent,
    baseProps: baseProps ?? this.baseProps,
    content: content ?? this.content,
    props: props ?? this.props,
    seq: seq ?? this.seq,
    step: step ?? this.step,
    sendError: sendError.present ? sendError.value : this.sendError,
    createdBy: createdBy.present ? createdBy.value : this.createdBy,
    createdAt: createdAt ?? this.createdAt,
    updatedBy: updatedBy.present ? updatedBy.value : this.updatedBy,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  NoteRow copyWithCompanion(NotePagesCompanion data) {
    return NoteRow(
      id: data.id.present ? data.id.value : this.id,
      base: data.base.present ? data.base.value : this.base,
      baseContent: data.baseContent.present
          ? data.baseContent.value
          : this.baseContent,
      baseProps: data.baseProps.present ? data.baseProps.value : this.baseProps,
      content: data.content.present ? data.content.value : this.content,
      props: data.props.present ? data.props.value : this.props,
      seq: data.seq.present ? data.seq.value : this.seq,
      step: data.step.present ? data.step.value : this.step,
      sendError: data.sendError.present ? data.sendError.value : this.sendError,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedBy: data.updatedBy.present ? data.updatedBy.value : this.updatedBy,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('NoteRow(')
          ..write('id: $id, ')
          ..write('base: $base, ')
          ..write('baseContent: $baseContent, ')
          ..write('baseProps: $baseProps, ')
          ..write('content: $content, ')
          ..write('props: $props, ')
          ..write('seq: $seq, ')
          ..write('step: $step, ')
          ..write('sendError: $sendError, ')
          ..write('createdBy: $createdBy, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedBy: $updatedBy, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    base,
    baseContent,
    baseProps,
    content,
    props,
    seq,
    step,
    sendError,
    createdBy,
    createdAt,
    updatedBy,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NoteRow &&
          other.id == this.id &&
          other.base == this.base &&
          other.baseContent == this.baseContent &&
          other.baseProps == this.baseProps &&
          other.content == this.content &&
          other.props == this.props &&
          other.seq == this.seq &&
          other.step == this.step &&
          other.sendError == this.sendError &&
          other.createdBy == this.createdBy &&
          other.createdAt == this.createdAt &&
          other.updatedBy == this.updatedBy &&
          other.updatedAt == this.updatedAt);
}

class NotePagesCompanion extends UpdateCompanion<NoteRow> {
  final Value<String> id;
  final Value<int> base;
  final Value<String> baseContent;
  final Value<String> baseProps;
  final Value<String> content;
  final Value<String> props;
  final Value<int> seq;
  final Value<String> step;
  final Value<String?> sendError;
  final Value<int?> createdBy;
  final Value<int> createdAt;
  final Value<int?> updatedBy;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const NotePagesCompanion({
    this.id = const Value.absent(),
    this.base = const Value.absent(),
    this.baseContent = const Value.absent(),
    this.baseProps = const Value.absent(),
    this.content = const Value.absent(),
    this.props = const Value.absent(),
    this.seq = const Value.absent(),
    this.step = const Value.absent(),
    this.sendError = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedBy = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  NotePagesCompanion.insert({
    required String id,
    this.base = const Value.absent(),
    required String baseContent,
    required String baseProps,
    required String content,
    required String props,
    this.seq = const Value.absent(),
    this.step = const Value.absent(),
    this.sendError = const Value.absent(),
    this.createdBy = const Value.absent(),
    required int createdAt,
    this.updatedBy = const Value.absent(),
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       baseContent = Value(baseContent),
       baseProps = Value(baseProps),
       content = Value(content),
       props = Value(props),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<NoteRow> custom({
    Expression<String>? id,
    Expression<int>? base,
    Expression<String>? baseContent,
    Expression<String>? baseProps,
    Expression<String>? content,
    Expression<String>? props,
    Expression<int>? seq,
    Expression<String>? step,
    Expression<String>? sendError,
    Expression<int>? createdBy,
    Expression<int>? createdAt,
    Expression<int>? updatedBy,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (base != null) 'base': base,
      if (baseContent != null) 'base_content': baseContent,
      if (baseProps != null) 'base_props': baseProps,
      if (content != null) 'content': content,
      if (props != null) 'props': props,
      if (seq != null) 'seq': seq,
      if (step != null) 'step': step,
      if (sendError != null) 'send_error': sendError,
      if (createdBy != null) 'created_by': createdBy,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedBy != null) 'updated_by': updatedBy,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  NotePagesCompanion copyWith({
    Value<String>? id,
    Value<int>? base,
    Value<String>? baseContent,
    Value<String>? baseProps,
    Value<String>? content,
    Value<String>? props,
    Value<int>? seq,
    Value<String>? step,
    Value<String?>? sendError,
    Value<int?>? createdBy,
    Value<int>? createdAt,
    Value<int?>? updatedBy,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return NotePagesCompanion(
      id: id ?? this.id,
      base: base ?? this.base,
      baseContent: baseContent ?? this.baseContent,
      baseProps: baseProps ?? this.baseProps,
      content: content ?? this.content,
      props: props ?? this.props,
      seq: seq ?? this.seq,
      step: step ?? this.step,
      sendError: sendError ?? this.sendError,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (base.present) {
      map['base'] = Variable<int>(base.value);
    }
    if (baseContent.present) {
      map['base_content'] = Variable<String>(baseContent.value);
    }
    if (baseProps.present) {
      map['base_props'] = Variable<String>(baseProps.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (props.present) {
      map['props'] = Variable<String>(props.value);
    }
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (step.present) {
      map['step'] = Variable<String>(step.value);
    }
    if (sendError.present) {
      map['send_error'] = Variable<String>(sendError.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<int>(createdBy.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedBy.present) {
      map['updated_by'] = Variable<int>(updatedBy.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NotePagesCompanion(')
          ..write('id: $id, ')
          ..write('base: $base, ')
          ..write('baseContent: $baseContent, ')
          ..write('baseProps: $baseProps, ')
          ..write('content: $content, ')
          ..write('props: $props, ')
          ..write('seq: $seq, ')
          ..write('step: $step, ')
          ..write('sendError: $sendError, ')
          ..write('createdBy: $createdBy, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedBy: $updatedBy, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $NoteOutboxTable extends NoteOutbox
    with TableInfo<$NoteOutboxTable, NoteOutboxItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $NoteOutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _pageIdMeta = const VerificationMeta('pageId');
  @override
  late final GeneratedColumn<String> pageId = GeneratedColumn<String>(
    'page_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _clientIdMeta = const VerificationMeta(
    'clientId',
  );
  @override
  late final GeneratedColumn<String> clientId = GeneratedColumn<String>(
    'client_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deltaMeta = const VerificationMeta('delta');
  @override
  late final GeneratedColumn<String> delta = GeneratedColumn<String>(
    'delta',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startedMeta = const VerificationMeta(
    'started',
  );
  @override
  late final GeneratedColumn<bool> started = GeneratedColumn<bool>(
    'started',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("started" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _failedMeta = const VerificationMeta('failed');
  @override
  late final GeneratedColumn<bool> failed = GeneratedColumn<bool>(
    'failed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("failed" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    pageId,
    kind,
    clientId,
    delta,
    payload,
    started,
    failed,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'note_outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<NoteOutboxItem> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('page_id')) {
      context.handle(
        _pageIdMeta,
        pageId.isAcceptableOrUnknown(data['page_id']!, _pageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_pageIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('client_id')) {
      context.handle(
        _clientIdMeta,
        clientId.isAcceptableOrUnknown(data['client_id']!, _clientIdMeta),
      );
    } else if (isInserting) {
      context.missing(_clientIdMeta);
    }
    if (data.containsKey('delta')) {
      context.handle(
        _deltaMeta,
        delta.isAcceptableOrUnknown(data['delta']!, _deltaMeta),
      );
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('started')) {
      context.handle(
        _startedMeta,
        started.isAcceptableOrUnknown(data['started']!, _startedMeta),
      );
    }
    if (data.containsKey('failed')) {
      context.handle(
        _failedMeta,
        failed.isAcceptableOrUnknown(data['failed']!, _failedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  NoteOutboxItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return NoteOutboxItem(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      pageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}page_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      clientId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}client_id'],
      )!,
      delta: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}delta'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      started: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}started'],
      )!,
      failed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}failed'],
      )!,
    );
  }

  @override
  $NoteOutboxTable createAlias(String alias) {
    return $NoteOutboxTable(attachedDatabase, alias);
  }
}

class NoteOutboxItem extends DataClass implements Insertable<NoteOutboxItem> {
  final int id;
  final String pageId;
  final String kind;

  /// The change's or comment's own ID, so that sending it twice does no harm.
  final String clientId;
  final String delta;
  final String payload;

  /// The server may have received it, so nothing is added to it any more.
  final bool started;
  final bool failed;
  const NoteOutboxItem({
    required this.id,
    required this.pageId,
    required this.kind,
    required this.clientId,
    required this.delta,
    required this.payload,
    required this.started,
    required this.failed,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['page_id'] = Variable<String>(pageId);
    map['kind'] = Variable<String>(kind);
    map['client_id'] = Variable<String>(clientId);
    map['delta'] = Variable<String>(delta);
    map['payload'] = Variable<String>(payload);
    map['started'] = Variable<bool>(started);
    map['failed'] = Variable<bool>(failed);
    return map;
  }

  NoteOutboxCompanion toCompanion(bool nullToAbsent) {
    return NoteOutboxCompanion(
      id: Value(id),
      pageId: Value(pageId),
      kind: Value(kind),
      clientId: Value(clientId),
      delta: Value(delta),
      payload: Value(payload),
      started: Value(started),
      failed: Value(failed),
    );
  }

  factory NoteOutboxItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return NoteOutboxItem(
      id: serializer.fromJson<int>(json['id']),
      pageId: serializer.fromJson<String>(json['pageId']),
      kind: serializer.fromJson<String>(json['kind']),
      clientId: serializer.fromJson<String>(json['clientId']),
      delta: serializer.fromJson<String>(json['delta']),
      payload: serializer.fromJson<String>(json['payload']),
      started: serializer.fromJson<bool>(json['started']),
      failed: serializer.fromJson<bool>(json['failed']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'pageId': serializer.toJson<String>(pageId),
      'kind': serializer.toJson<String>(kind),
      'clientId': serializer.toJson<String>(clientId),
      'delta': serializer.toJson<String>(delta),
      'payload': serializer.toJson<String>(payload),
      'started': serializer.toJson<bool>(started),
      'failed': serializer.toJson<bool>(failed),
    };
  }

  NoteOutboxItem copyWith({
    int? id,
    String? pageId,
    String? kind,
    String? clientId,
    String? delta,
    String? payload,
    bool? started,
    bool? failed,
  }) => NoteOutboxItem(
    id: id ?? this.id,
    pageId: pageId ?? this.pageId,
    kind: kind ?? this.kind,
    clientId: clientId ?? this.clientId,
    delta: delta ?? this.delta,
    payload: payload ?? this.payload,
    started: started ?? this.started,
    failed: failed ?? this.failed,
  );
  NoteOutboxItem copyWithCompanion(NoteOutboxCompanion data) {
    return NoteOutboxItem(
      id: data.id.present ? data.id.value : this.id,
      pageId: data.pageId.present ? data.pageId.value : this.pageId,
      kind: data.kind.present ? data.kind.value : this.kind,
      clientId: data.clientId.present ? data.clientId.value : this.clientId,
      delta: data.delta.present ? data.delta.value : this.delta,
      payload: data.payload.present ? data.payload.value : this.payload,
      started: data.started.present ? data.started.value : this.started,
      failed: data.failed.present ? data.failed.value : this.failed,
    );
  }

  @override
  String toString() {
    return (StringBuffer('NoteOutboxItem(')
          ..write('id: $id, ')
          ..write('pageId: $pageId, ')
          ..write('kind: $kind, ')
          ..write('clientId: $clientId, ')
          ..write('delta: $delta, ')
          ..write('payload: $payload, ')
          ..write('started: $started, ')
          ..write('failed: $failed')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, pageId, kind, clientId, delta, payload, started, failed);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NoteOutboxItem &&
          other.id == this.id &&
          other.pageId == this.pageId &&
          other.kind == this.kind &&
          other.clientId == this.clientId &&
          other.delta == this.delta &&
          other.payload == this.payload &&
          other.started == this.started &&
          other.failed == this.failed);
}

class NoteOutboxCompanion extends UpdateCompanion<NoteOutboxItem> {
  final Value<int> id;
  final Value<String> pageId;
  final Value<String> kind;
  final Value<String> clientId;
  final Value<String> delta;
  final Value<String> payload;
  final Value<bool> started;
  final Value<bool> failed;
  const NoteOutboxCompanion({
    this.id = const Value.absent(),
    this.pageId = const Value.absent(),
    this.kind = const Value.absent(),
    this.clientId = const Value.absent(),
    this.delta = const Value.absent(),
    this.payload = const Value.absent(),
    this.started = const Value.absent(),
    this.failed = const Value.absent(),
  });
  NoteOutboxCompanion.insert({
    this.id = const Value.absent(),
    required String pageId,
    required String kind,
    required String clientId,
    this.delta = const Value.absent(),
    required String payload,
    this.started = const Value.absent(),
    this.failed = const Value.absent(),
  }) : pageId = Value(pageId),
       kind = Value(kind),
       clientId = Value(clientId),
       payload = Value(payload);
  static Insertable<NoteOutboxItem> custom({
    Expression<int>? id,
    Expression<String>? pageId,
    Expression<String>? kind,
    Expression<String>? clientId,
    Expression<String>? delta,
    Expression<String>? payload,
    Expression<bool>? started,
    Expression<bool>? failed,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (pageId != null) 'page_id': pageId,
      if (kind != null) 'kind': kind,
      if (clientId != null) 'client_id': clientId,
      if (delta != null) 'delta': delta,
      if (payload != null) 'payload': payload,
      if (started != null) 'started': started,
      if (failed != null) 'failed': failed,
    });
  }

  NoteOutboxCompanion copyWith({
    Value<int>? id,
    Value<String>? pageId,
    Value<String>? kind,
    Value<String>? clientId,
    Value<String>? delta,
    Value<String>? payload,
    Value<bool>? started,
    Value<bool>? failed,
  }) {
    return NoteOutboxCompanion(
      id: id ?? this.id,
      pageId: pageId ?? this.pageId,
      kind: kind ?? this.kind,
      clientId: clientId ?? this.clientId,
      delta: delta ?? this.delta,
      payload: payload ?? this.payload,
      started: started ?? this.started,
      failed: failed ?? this.failed,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (pageId.present) {
      map['page_id'] = Variable<String>(pageId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (clientId.present) {
      map['client_id'] = Variable<String>(clientId.value);
    }
    if (delta.present) {
      map['delta'] = Variable<String>(delta.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (started.present) {
      map['started'] = Variable<bool>(started.value);
    }
    if (failed.present) {
      map['failed'] = Variable<bool>(failed.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NoteOutboxCompanion(')
          ..write('id: $id, ')
          ..write('pageId: $pageId, ')
          ..write('kind: $kind, ')
          ..write('clientId: $clientId, ')
          ..write('delta: $delta, ')
          ..write('payload: $payload, ')
          ..write('started: $started, ')
          ..write('failed: $failed')
          ..write(')'))
        .toString();
  }
}

class $NoteCommentsTable extends NoteComments
    with TableInfo<$NoteCommentsTable, NoteCommentRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $NoteCommentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pageIdMeta = const VerificationMeta('pageId');
  @override
  late final GeneratedColumn<String> pageId = GeneratedColumn<String>(
    'page_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _revMeta = const VerificationMeta('rev');
  @override
  late final GeneratedColumn<int> rev = GeneratedColumn<int>(
    'rev',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _baseMeta = const VerificationMeta('base');
  @override
  late final GeneratedColumn<String> base = GeneratedColumn<String>(
    'base',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, pageId, rev, base, body];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'note_comments';
  @override
  VerificationContext validateIntegrity(
    Insertable<NoteCommentRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('page_id')) {
      context.handle(
        _pageIdMeta,
        pageId.isAcceptableOrUnknown(data['page_id']!, _pageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_pageIdMeta);
    }
    if (data.containsKey('rev')) {
      context.handle(
        _revMeta,
        rev.isAcceptableOrUnknown(data['rev']!, _revMeta),
      );
    }
    if (data.containsKey('base')) {
      context.handle(
        _baseMeta,
        base.isAcceptableOrUnknown(data['base']!, _baseMeta),
      );
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  NoteCommentRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return NoteCommentRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      pageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}page_id'],
      )!,
      rev: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rev'],
      )!,
      base: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}base'],
      ),
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
    );
  }

  @override
  $NoteCommentsTable createAlias(String alias) {
    return $NoteCommentsTable(attachedDatabase, alias);
  }
}

class NoteCommentRow extends DataClass implements Insertable<NoteCommentRow> {
  final String id;
  final String pageId;
  final int rev;

  /// As the server has it, or null while it doesn't.
  final String? base;

  /// With the changes that still wait in the outbox.
  final String body;
  const NoteCommentRow({
    required this.id,
    required this.pageId,
    required this.rev,
    this.base,
    required this.body,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['page_id'] = Variable<String>(pageId);
    map['rev'] = Variable<int>(rev);
    if (!nullToAbsent || base != null) {
      map['base'] = Variable<String>(base);
    }
    map['body'] = Variable<String>(body);
    return map;
  }

  NoteCommentsCompanion toCompanion(bool nullToAbsent) {
    return NoteCommentsCompanion(
      id: Value(id),
      pageId: Value(pageId),
      rev: Value(rev),
      base: base == null && nullToAbsent ? const Value.absent() : Value(base),
      body: Value(body),
    );
  }

  factory NoteCommentRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return NoteCommentRow(
      id: serializer.fromJson<String>(json['id']),
      pageId: serializer.fromJson<String>(json['pageId']),
      rev: serializer.fromJson<int>(json['rev']),
      base: serializer.fromJson<String?>(json['base']),
      body: serializer.fromJson<String>(json['body']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'pageId': serializer.toJson<String>(pageId),
      'rev': serializer.toJson<int>(rev),
      'base': serializer.toJson<String?>(base),
      'body': serializer.toJson<String>(body),
    };
  }

  NoteCommentRow copyWith({
    String? id,
    String? pageId,
    int? rev,
    Value<String?> base = const Value.absent(),
    String? body,
  }) => NoteCommentRow(
    id: id ?? this.id,
    pageId: pageId ?? this.pageId,
    rev: rev ?? this.rev,
    base: base.present ? base.value : this.base,
    body: body ?? this.body,
  );
  NoteCommentRow copyWithCompanion(NoteCommentsCompanion data) {
    return NoteCommentRow(
      id: data.id.present ? data.id.value : this.id,
      pageId: data.pageId.present ? data.pageId.value : this.pageId,
      rev: data.rev.present ? data.rev.value : this.rev,
      base: data.base.present ? data.base.value : this.base,
      body: data.body.present ? data.body.value : this.body,
    );
  }

  @override
  String toString() {
    return (StringBuffer('NoteCommentRow(')
          ..write('id: $id, ')
          ..write('pageId: $pageId, ')
          ..write('rev: $rev, ')
          ..write('base: $base, ')
          ..write('body: $body')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, pageId, rev, base, body);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NoteCommentRow &&
          other.id == this.id &&
          other.pageId == this.pageId &&
          other.rev == this.rev &&
          other.base == this.base &&
          other.body == this.body);
}

class NoteCommentsCompanion extends UpdateCompanion<NoteCommentRow> {
  final Value<String> id;
  final Value<String> pageId;
  final Value<int> rev;
  final Value<String?> base;
  final Value<String> body;
  final Value<int> rowid;
  const NoteCommentsCompanion({
    this.id = const Value.absent(),
    this.pageId = const Value.absent(),
    this.rev = const Value.absent(),
    this.base = const Value.absent(),
    this.body = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  NoteCommentsCompanion.insert({
    required String id,
    required String pageId,
    this.rev = const Value.absent(),
    this.base = const Value.absent(),
    required String body,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       pageId = Value(pageId),
       body = Value(body);
  static Insertable<NoteCommentRow> custom({
    Expression<String>? id,
    Expression<String>? pageId,
    Expression<int>? rev,
    Expression<String>? base,
    Expression<String>? body,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (pageId != null) 'page_id': pageId,
      if (rev != null) 'rev': rev,
      if (base != null) 'base': base,
      if (body != null) 'body': body,
      if (rowid != null) 'rowid': rowid,
    });
  }

  NoteCommentsCompanion copyWith({
    Value<String>? id,
    Value<String>? pageId,
    Value<int>? rev,
    Value<String?>? base,
    Value<String>? body,
    Value<int>? rowid,
  }) {
    return NoteCommentsCompanion(
      id: id ?? this.id,
      pageId: pageId ?? this.pageId,
      rev: rev ?? this.rev,
      base: base ?? this.base,
      body: body ?? this.body,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (pageId.present) {
      map['page_id'] = Variable<String>(pageId.value);
    }
    if (rev.present) {
      map['rev'] = Variable<int>(rev.value);
    }
    if (base.present) {
      map['base'] = Variable<String>(base.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NoteCommentsCompanion(')
          ..write('id: $id, ')
          ..write('pageId: $pageId, ')
          ..write('rev: $rev, ')
          ..write('base: $base, ')
          ..write('body: $body, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$ChatDatabase extends GeneratedDatabase {
  _$ChatDatabase(QueryExecutor e) : super(e);
  $ChatDatabaseManager get managers => $ChatDatabaseManager(this);
  late final $MessagesTable messages = $MessagesTable(this);
  late final $OutboxTable outbox = $OutboxTable(this);
  late final $FilesTable files = $FilesTable(this);
  late final $SettingsTable settings = $SettingsTable(this);
  late final $NotePagesTable notePages = $NotePagesTable(this);
  late final $NoteOutboxTable noteOutbox = $NoteOutboxTable(this);
  late final $NoteCommentsTable noteComments = $NoteCommentsTable(this);
  late final Index messagesOrder = Index(
    'messages_order',
    'CREATE INDEX messages_order ON messages (server_id, created_at)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    messages,
    outbox,
    files,
    settings,
    notePages,
    noteOutbox,
    noteComments,
    messagesOrder,
  ];
}

typedef $$MessagesTableCreateCompanionBuilder =
    MessagesCompanion Function({
      required String localId,
      Value<int?> serverId,
      Value<int> rev,
      required int authorId,
      required int createdAt,
      required String body,
      Value<bool> hidden,
      Value<String?> sendError,
      Value<int> rowid,
    });
typedef $$MessagesTableUpdateCompanionBuilder =
    MessagesCompanion Function({
      Value<String> localId,
      Value<int?> serverId,
      Value<int> rev,
      Value<int> authorId,
      Value<int> createdAt,
      Value<String> body,
      Value<bool> hidden,
      Value<String?> sendError,
      Value<int> rowid,
    });

class $$MessagesTableFilterComposer
    extends Composer<_$ChatDatabase, $MessagesTable> {
  $$MessagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get localId => $composableBuilder(
    column: $table.localId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get rev => $composableBuilder(
    column: $table.rev,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get authorId => $composableBuilder(
    column: $table.authorId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sendError => $composableBuilder(
    column: $table.sendError,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MessagesTableOrderingComposer
    extends Composer<_$ChatDatabase, $MessagesTable> {
  $$MessagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get localId => $composableBuilder(
    column: $table.localId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get rev => $composableBuilder(
    column: $table.rev,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get authorId => $composableBuilder(
    column: $table.authorId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sendError => $composableBuilder(
    column: $table.sendError,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MessagesTableAnnotationComposer
    extends Composer<_$ChatDatabase, $MessagesTable> {
  $$MessagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get localId =>
      $composableBuilder(column: $table.localId, builder: (column) => column);

  GeneratedColumn<int> get serverId =>
      $composableBuilder(column: $table.serverId, builder: (column) => column);

  GeneratedColumn<int> get rev =>
      $composableBuilder(column: $table.rev, builder: (column) => column);

  GeneratedColumn<int> get authorId =>
      $composableBuilder(column: $table.authorId, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<bool> get hidden =>
      $composableBuilder(column: $table.hidden, builder: (column) => column);

  GeneratedColumn<String> get sendError =>
      $composableBuilder(column: $table.sendError, builder: (column) => column);
}

class $$MessagesTableTableManager
    extends
        RootTableManager<
          _$ChatDatabase,
          $MessagesTable,
          Message,
          $$MessagesTableFilterComposer,
          $$MessagesTableOrderingComposer,
          $$MessagesTableAnnotationComposer,
          $$MessagesTableCreateCompanionBuilder,
          $$MessagesTableUpdateCompanionBuilder,
          (Message, BaseReferences<_$ChatDatabase, $MessagesTable, Message>),
          Message,
          PrefetchHooks Function()
        > {
  $$MessagesTableTableManager(_$ChatDatabase db, $MessagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MessagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MessagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MessagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> localId = const Value.absent(),
                Value<int?> serverId = const Value.absent(),
                Value<int> rev = const Value.absent(),
                Value<int> authorId = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<bool> hidden = const Value.absent(),
                Value<String?> sendError = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MessagesCompanion(
                localId: localId,
                serverId: serverId,
                rev: rev,
                authorId: authorId,
                createdAt: createdAt,
                body: body,
                hidden: hidden,
                sendError: sendError,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String localId,
                Value<int?> serverId = const Value.absent(),
                Value<int> rev = const Value.absent(),
                required int authorId,
                required int createdAt,
                required String body,
                Value<bool> hidden = const Value.absent(),
                Value<String?> sendError = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MessagesCompanion.insert(
                localId: localId,
                serverId: serverId,
                rev: rev,
                authorId: authorId,
                createdAt: createdAt,
                body: body,
                hidden: hidden,
                sendError: sendError,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MessagesTableProcessedTableManager =
    ProcessedTableManager<
      _$ChatDatabase,
      $MessagesTable,
      Message,
      $$MessagesTableFilterComposer,
      $$MessagesTableOrderingComposer,
      $$MessagesTableAnnotationComposer,
      $$MessagesTableCreateCompanionBuilder,
      $$MessagesTableUpdateCompanionBuilder,
      (Message, BaseReferences<_$ChatDatabase, $MessagesTable, Message>),
      Message,
      PrefetchHooks Function()
    >;
typedef $$OutboxTableCreateCompanionBuilder =
    OutboxCompanion Function({
      Value<int> id,
      required String localId,
      required String kind,
      required String payload,
      Value<bool> started,
      Value<bool> failed,
    });
typedef $$OutboxTableUpdateCompanionBuilder =
    OutboxCompanion Function({
      Value<int> id,
      Value<String> localId,
      Value<String> kind,
      Value<String> payload,
      Value<bool> started,
      Value<bool> failed,
    });

class $$OutboxTableFilterComposer
    extends Composer<_$ChatDatabase, $OutboxTable> {
  $$OutboxTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localId => $composableBuilder(
    column: $table.localId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get started => $composableBuilder(
    column: $table.started,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get failed => $composableBuilder(
    column: $table.failed,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OutboxTableOrderingComposer
    extends Composer<_$ChatDatabase, $OutboxTable> {
  $$OutboxTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localId => $composableBuilder(
    column: $table.localId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get started => $composableBuilder(
    column: $table.started,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get failed => $composableBuilder(
    column: $table.failed,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OutboxTableAnnotationComposer
    extends Composer<_$ChatDatabase, $OutboxTable> {
  $$OutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get localId =>
      $composableBuilder(column: $table.localId, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<bool> get started =>
      $composableBuilder(column: $table.started, builder: (column) => column);

  GeneratedColumn<bool> get failed =>
      $composableBuilder(column: $table.failed, builder: (column) => column);
}

class $$OutboxTableTableManager
    extends
        RootTableManager<
          _$ChatDatabase,
          $OutboxTable,
          OutboxItem,
          $$OutboxTableFilterComposer,
          $$OutboxTableOrderingComposer,
          $$OutboxTableAnnotationComposer,
          $$OutboxTableCreateCompanionBuilder,
          $$OutboxTableUpdateCompanionBuilder,
          (
            OutboxItem,
            BaseReferences<_$ChatDatabase, $OutboxTable, OutboxItem>,
          ),
          OutboxItem,
          PrefetchHooks Function()
        > {
  $$OutboxTableTableManager(_$ChatDatabase db, $OutboxTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$OutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> localId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<bool> started = const Value.absent(),
                Value<bool> failed = const Value.absent(),
              }) => OutboxCompanion(
                id: id,
                localId: localId,
                kind: kind,
                payload: payload,
                started: started,
                failed: failed,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String localId,
                required String kind,
                required String payload,
                Value<bool> started = const Value.absent(),
                Value<bool> failed = const Value.absent(),
              }) => OutboxCompanion.insert(
                id: id,
                localId: localId,
                kind: kind,
                payload: payload,
                started: started,
                failed: failed,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$ChatDatabase,
      $OutboxTable,
      OutboxItem,
      $$OutboxTableFilterComposer,
      $$OutboxTableOrderingComposer,
      $$OutboxTableAnnotationComposer,
      $$OutboxTableCreateCompanionBuilder,
      $$OutboxTableUpdateCompanionBuilder,
      (OutboxItem, BaseReferences<_$ChatDatabase, $OutboxTable, OutboxItem>),
      OutboxItem,
      PrefetchHooks Function()
    >;
typedef $$FilesTableCreateCompanionBuilder =
    FilesCompanion Function({
      required String key,
      required Uint8List bytes,
      required int size,
      required int usedAt,
      Value<bool> pinned,
      Value<int> rowid,
    });
typedef $$FilesTableUpdateCompanionBuilder =
    FilesCompanion Function({
      Value<String> key,
      Value<Uint8List> bytes,
      Value<int> size,
      Value<int> usedAt,
      Value<bool> pinned,
      Value<int> rowid,
    });

class $$FilesTableFilterComposer extends Composer<_$ChatDatabase, $FilesTable> {
  $$FilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get bytes => $composableBuilder(
    column: $table.bytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get size => $composableBuilder(
    column: $table.size,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get usedAt => $composableBuilder(
    column: $table.usedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get pinned => $composableBuilder(
    column: $table.pinned,
    builder: (column) => ColumnFilters(column),
  );
}

class $$FilesTableOrderingComposer
    extends Composer<_$ChatDatabase, $FilesTable> {
  $$FilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get bytes => $composableBuilder(
    column: $table.bytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get size => $composableBuilder(
    column: $table.size,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get usedAt => $composableBuilder(
    column: $table.usedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get pinned => $composableBuilder(
    column: $table.pinned,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$FilesTableAnnotationComposer
    extends Composer<_$ChatDatabase, $FilesTable> {
  $$FilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<Uint8List> get bytes =>
      $composableBuilder(column: $table.bytes, builder: (column) => column);

  GeneratedColumn<int> get size =>
      $composableBuilder(column: $table.size, builder: (column) => column);

  GeneratedColumn<int> get usedAt =>
      $composableBuilder(column: $table.usedAt, builder: (column) => column);

  GeneratedColumn<bool> get pinned =>
      $composableBuilder(column: $table.pinned, builder: (column) => column);
}

class $$FilesTableTableManager
    extends
        RootTableManager<
          _$ChatDatabase,
          $FilesTable,
          StoredFile,
          $$FilesTableFilterComposer,
          $$FilesTableOrderingComposer,
          $$FilesTableAnnotationComposer,
          $$FilesTableCreateCompanionBuilder,
          $$FilesTableUpdateCompanionBuilder,
          (StoredFile, BaseReferences<_$ChatDatabase, $FilesTable, StoredFile>),
          StoredFile,
          PrefetchHooks Function()
        > {
  $$FilesTableTableManager(_$ChatDatabase db, $FilesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<Uint8List> bytes = const Value.absent(),
                Value<int> size = const Value.absent(),
                Value<int> usedAt = const Value.absent(),
                Value<bool> pinned = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FilesCompanion(
                key: key,
                bytes: bytes,
                size: size,
                usedAt: usedAt,
                pinned: pinned,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required Uint8List bytes,
                required int size,
                required int usedAt,
                Value<bool> pinned = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FilesCompanion.insert(
                key: key,
                bytes: bytes,
                size: size,
                usedAt: usedAt,
                pinned: pinned,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$FilesTableProcessedTableManager =
    ProcessedTableManager<
      _$ChatDatabase,
      $FilesTable,
      StoredFile,
      $$FilesTableFilterComposer,
      $$FilesTableOrderingComposer,
      $$FilesTableAnnotationComposer,
      $$FilesTableCreateCompanionBuilder,
      $$FilesTableUpdateCompanionBuilder,
      (StoredFile, BaseReferences<_$ChatDatabase, $FilesTable, StoredFile>),
      StoredFile,
      PrefetchHooks Function()
    >;
typedef $$SettingsTableCreateCompanionBuilder =
    SettingsCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$SettingsTableUpdateCompanionBuilder =
    SettingsCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$SettingsTableFilterComposer
    extends Composer<_$ChatDatabase, $SettingsTable> {
  $$SettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SettingsTableOrderingComposer
    extends Composer<_$ChatDatabase, $SettingsTable> {
  $$SettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SettingsTableAnnotationComposer
    extends Composer<_$ChatDatabase, $SettingsTable> {
  $$SettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$SettingsTableTableManager
    extends
        RootTableManager<
          _$ChatDatabase,
          $SettingsTable,
          Setting,
          $$SettingsTableFilterComposer,
          $$SettingsTableOrderingComposer,
          $$SettingsTableAnnotationComposer,
          $$SettingsTableCreateCompanionBuilder,
          $$SettingsTableUpdateCompanionBuilder,
          (Setting, BaseReferences<_$ChatDatabase, $SettingsTable, Setting>),
          Setting,
          PrefetchHooks Function()
        > {
  $$SettingsTableTableManager(_$ChatDatabase db, $SettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SettingsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => SettingsCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$ChatDatabase,
      $SettingsTable,
      Setting,
      $$SettingsTableFilterComposer,
      $$SettingsTableOrderingComposer,
      $$SettingsTableAnnotationComposer,
      $$SettingsTableCreateCompanionBuilder,
      $$SettingsTableUpdateCompanionBuilder,
      (Setting, BaseReferences<_$ChatDatabase, $SettingsTable, Setting>),
      Setting,
      PrefetchHooks Function()
    >;
typedef $$NotePagesTableCreateCompanionBuilder =
    NotePagesCompanion Function({
      required String id,
      Value<int> base,
      required String baseContent,
      required String baseProps,
      required String content,
      required String props,
      Value<int> seq,
      Value<String> step,
      Value<String?> sendError,
      Value<int?> createdBy,
      required int createdAt,
      Value<int?> updatedBy,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$NotePagesTableUpdateCompanionBuilder =
    NotePagesCompanion Function({
      Value<String> id,
      Value<int> base,
      Value<String> baseContent,
      Value<String> baseProps,
      Value<String> content,
      Value<String> props,
      Value<int> seq,
      Value<String> step,
      Value<String?> sendError,
      Value<int?> createdBy,
      Value<int> createdAt,
      Value<int?> updatedBy,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $$NotePagesTableFilterComposer
    extends Composer<_$ChatDatabase, $NotePagesTable> {
  $$NotePagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get base => $composableBuilder(
    column: $table.base,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baseContent => $composableBuilder(
    column: $table.baseContent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baseProps => $composableBuilder(
    column: $table.baseProps,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get props => $composableBuilder(
    column: $table.props,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get step => $composableBuilder(
    column: $table.step,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sendError => $composableBuilder(
    column: $table.sendError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedBy => $composableBuilder(
    column: $table.updatedBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$NotePagesTableOrderingComposer
    extends Composer<_$ChatDatabase, $NotePagesTable> {
  $$NotePagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get base => $composableBuilder(
    column: $table.base,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baseContent => $composableBuilder(
    column: $table.baseContent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baseProps => $composableBuilder(
    column: $table.baseProps,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get props => $composableBuilder(
    column: $table.props,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seq => $composableBuilder(
    column: $table.seq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get step => $composableBuilder(
    column: $table.step,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sendError => $composableBuilder(
    column: $table.sendError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedBy => $composableBuilder(
    column: $table.updatedBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$NotePagesTableAnnotationComposer
    extends Composer<_$ChatDatabase, $NotePagesTable> {
  $$NotePagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get base =>
      $composableBuilder(column: $table.base, builder: (column) => column);

  GeneratedColumn<String> get baseContent => $composableBuilder(
    column: $table.baseContent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get baseProps =>
      $composableBuilder(column: $table.baseProps, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get props =>
      $composableBuilder(column: $table.props, builder: (column) => column);

  GeneratedColumn<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => column);

  GeneratedColumn<String> get step =>
      $composableBuilder(column: $table.step, builder: (column) => column);

  GeneratedColumn<String> get sendError =>
      $composableBuilder(column: $table.sendError, builder: (column) => column);

  GeneratedColumn<int> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedBy =>
      $composableBuilder(column: $table.updatedBy, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$NotePagesTableTableManager
    extends
        RootTableManager<
          _$ChatDatabase,
          $NotePagesTable,
          NoteRow,
          $$NotePagesTableFilterComposer,
          $$NotePagesTableOrderingComposer,
          $$NotePagesTableAnnotationComposer,
          $$NotePagesTableCreateCompanionBuilder,
          $$NotePagesTableUpdateCompanionBuilder,
          (NoteRow, BaseReferences<_$ChatDatabase, $NotePagesTable, NoteRow>),
          NoteRow,
          PrefetchHooks Function()
        > {
  $$NotePagesTableTableManager(_$ChatDatabase db, $NotePagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$NotePagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$NotePagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$NotePagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> base = const Value.absent(),
                Value<String> baseContent = const Value.absent(),
                Value<String> baseProps = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> props = const Value.absent(),
                Value<int> seq = const Value.absent(),
                Value<String> step = const Value.absent(),
                Value<String?> sendError = const Value.absent(),
                Value<int?> createdBy = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int?> updatedBy = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NotePagesCompanion(
                id: id,
                base: base,
                baseContent: baseContent,
                baseProps: baseProps,
                content: content,
                props: props,
                seq: seq,
                step: step,
                sendError: sendError,
                createdBy: createdBy,
                createdAt: createdAt,
                updatedBy: updatedBy,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<int> base = const Value.absent(),
                required String baseContent,
                required String baseProps,
                required String content,
                required String props,
                Value<int> seq = const Value.absent(),
                Value<String> step = const Value.absent(),
                Value<String?> sendError = const Value.absent(),
                Value<int?> createdBy = const Value.absent(),
                required int createdAt,
                Value<int?> updatedBy = const Value.absent(),
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => NotePagesCompanion.insert(
                id: id,
                base: base,
                baseContent: baseContent,
                baseProps: baseProps,
                content: content,
                props: props,
                seq: seq,
                step: step,
                sendError: sendError,
                createdBy: createdBy,
                createdAt: createdAt,
                updatedBy: updatedBy,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$NotePagesTableProcessedTableManager =
    ProcessedTableManager<
      _$ChatDatabase,
      $NotePagesTable,
      NoteRow,
      $$NotePagesTableFilterComposer,
      $$NotePagesTableOrderingComposer,
      $$NotePagesTableAnnotationComposer,
      $$NotePagesTableCreateCompanionBuilder,
      $$NotePagesTableUpdateCompanionBuilder,
      (NoteRow, BaseReferences<_$ChatDatabase, $NotePagesTable, NoteRow>),
      NoteRow,
      PrefetchHooks Function()
    >;
typedef $$NoteOutboxTableCreateCompanionBuilder =
    NoteOutboxCompanion Function({
      Value<int> id,
      required String pageId,
      required String kind,
      required String clientId,
      Value<String> delta,
      required String payload,
      Value<bool> started,
      Value<bool> failed,
    });
typedef $$NoteOutboxTableUpdateCompanionBuilder =
    NoteOutboxCompanion Function({
      Value<int> id,
      Value<String> pageId,
      Value<String> kind,
      Value<String> clientId,
      Value<String> delta,
      Value<String> payload,
      Value<bool> started,
      Value<bool> failed,
    });

class $$NoteOutboxTableFilterComposer
    extends Composer<_$ChatDatabase, $NoteOutboxTable> {
  $$NoteOutboxTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pageId => $composableBuilder(
    column: $table.pageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get clientId => $composableBuilder(
    column: $table.clientId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get delta => $composableBuilder(
    column: $table.delta,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get started => $composableBuilder(
    column: $table.started,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get failed => $composableBuilder(
    column: $table.failed,
    builder: (column) => ColumnFilters(column),
  );
}

class $$NoteOutboxTableOrderingComposer
    extends Composer<_$ChatDatabase, $NoteOutboxTable> {
  $$NoteOutboxTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pageId => $composableBuilder(
    column: $table.pageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get clientId => $composableBuilder(
    column: $table.clientId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get delta => $composableBuilder(
    column: $table.delta,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get started => $composableBuilder(
    column: $table.started,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get failed => $composableBuilder(
    column: $table.failed,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$NoteOutboxTableAnnotationComposer
    extends Composer<_$ChatDatabase, $NoteOutboxTable> {
  $$NoteOutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get pageId =>
      $composableBuilder(column: $table.pageId, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get clientId =>
      $composableBuilder(column: $table.clientId, builder: (column) => column);

  GeneratedColumn<String> get delta =>
      $composableBuilder(column: $table.delta, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<bool> get started =>
      $composableBuilder(column: $table.started, builder: (column) => column);

  GeneratedColumn<bool> get failed =>
      $composableBuilder(column: $table.failed, builder: (column) => column);
}

class $$NoteOutboxTableTableManager
    extends
        RootTableManager<
          _$ChatDatabase,
          $NoteOutboxTable,
          NoteOutboxItem,
          $$NoteOutboxTableFilterComposer,
          $$NoteOutboxTableOrderingComposer,
          $$NoteOutboxTableAnnotationComposer,
          $$NoteOutboxTableCreateCompanionBuilder,
          $$NoteOutboxTableUpdateCompanionBuilder,
          (
            NoteOutboxItem,
            BaseReferences<_$ChatDatabase, $NoteOutboxTable, NoteOutboxItem>,
          ),
          NoteOutboxItem,
          PrefetchHooks Function()
        > {
  $$NoteOutboxTableTableManager(_$ChatDatabase db, $NoteOutboxTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$NoteOutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$NoteOutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$NoteOutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> pageId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> clientId = const Value.absent(),
                Value<String> delta = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<bool> started = const Value.absent(),
                Value<bool> failed = const Value.absent(),
              }) => NoteOutboxCompanion(
                id: id,
                pageId: pageId,
                kind: kind,
                clientId: clientId,
                delta: delta,
                payload: payload,
                started: started,
                failed: failed,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String pageId,
                required String kind,
                required String clientId,
                Value<String> delta = const Value.absent(),
                required String payload,
                Value<bool> started = const Value.absent(),
                Value<bool> failed = const Value.absent(),
              }) => NoteOutboxCompanion.insert(
                id: id,
                pageId: pageId,
                kind: kind,
                clientId: clientId,
                delta: delta,
                payload: payload,
                started: started,
                failed: failed,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$NoteOutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$ChatDatabase,
      $NoteOutboxTable,
      NoteOutboxItem,
      $$NoteOutboxTableFilterComposer,
      $$NoteOutboxTableOrderingComposer,
      $$NoteOutboxTableAnnotationComposer,
      $$NoteOutboxTableCreateCompanionBuilder,
      $$NoteOutboxTableUpdateCompanionBuilder,
      (
        NoteOutboxItem,
        BaseReferences<_$ChatDatabase, $NoteOutboxTable, NoteOutboxItem>,
      ),
      NoteOutboxItem,
      PrefetchHooks Function()
    >;
typedef $$NoteCommentsTableCreateCompanionBuilder =
    NoteCommentsCompanion Function({
      required String id,
      required String pageId,
      Value<int> rev,
      Value<String?> base,
      required String body,
      Value<int> rowid,
    });
typedef $$NoteCommentsTableUpdateCompanionBuilder =
    NoteCommentsCompanion Function({
      Value<String> id,
      Value<String> pageId,
      Value<int> rev,
      Value<String?> base,
      Value<String> body,
      Value<int> rowid,
    });

class $$NoteCommentsTableFilterComposer
    extends Composer<_$ChatDatabase, $NoteCommentsTable> {
  $$NoteCommentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pageId => $composableBuilder(
    column: $table.pageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get rev => $composableBuilder(
    column: $table.rev,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get base => $composableBuilder(
    column: $table.base,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );
}

class $$NoteCommentsTableOrderingComposer
    extends Composer<_$ChatDatabase, $NoteCommentsTable> {
  $$NoteCommentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pageId => $composableBuilder(
    column: $table.pageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get rev => $composableBuilder(
    column: $table.rev,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get base => $composableBuilder(
    column: $table.base,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$NoteCommentsTableAnnotationComposer
    extends Composer<_$ChatDatabase, $NoteCommentsTable> {
  $$NoteCommentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get pageId =>
      $composableBuilder(column: $table.pageId, builder: (column) => column);

  GeneratedColumn<int> get rev =>
      $composableBuilder(column: $table.rev, builder: (column) => column);

  GeneratedColumn<String> get base =>
      $composableBuilder(column: $table.base, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);
}

class $$NoteCommentsTableTableManager
    extends
        RootTableManager<
          _$ChatDatabase,
          $NoteCommentsTable,
          NoteCommentRow,
          $$NoteCommentsTableFilterComposer,
          $$NoteCommentsTableOrderingComposer,
          $$NoteCommentsTableAnnotationComposer,
          $$NoteCommentsTableCreateCompanionBuilder,
          $$NoteCommentsTableUpdateCompanionBuilder,
          (
            NoteCommentRow,
            BaseReferences<_$ChatDatabase, $NoteCommentsTable, NoteCommentRow>,
          ),
          NoteCommentRow,
          PrefetchHooks Function()
        > {
  $$NoteCommentsTableTableManager(_$ChatDatabase db, $NoteCommentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$NoteCommentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$NoteCommentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$NoteCommentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> pageId = const Value.absent(),
                Value<int> rev = const Value.absent(),
                Value<String?> base = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NoteCommentsCompanion(
                id: id,
                pageId: pageId,
                rev: rev,
                base: base,
                body: body,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String pageId,
                Value<int> rev = const Value.absent(),
                Value<String?> base = const Value.absent(),
                required String body,
                Value<int> rowid = const Value.absent(),
              }) => NoteCommentsCompanion.insert(
                id: id,
                pageId: pageId,
                rev: rev,
                base: base,
                body: body,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$NoteCommentsTableProcessedTableManager =
    ProcessedTableManager<
      _$ChatDatabase,
      $NoteCommentsTable,
      NoteCommentRow,
      $$NoteCommentsTableFilterComposer,
      $$NoteCommentsTableOrderingComposer,
      $$NoteCommentsTableAnnotationComposer,
      $$NoteCommentsTableCreateCompanionBuilder,
      $$NoteCommentsTableUpdateCompanionBuilder,
      (
        NoteCommentRow,
        BaseReferences<_$ChatDatabase, $NoteCommentsTable, NoteCommentRow>,
      ),
      NoteCommentRow,
      PrefetchHooks Function()
    >;

class $ChatDatabaseManager {
  final _$ChatDatabase _db;
  $ChatDatabaseManager(this._db);
  $$MessagesTableTableManager get messages =>
      $$MessagesTableTableManager(_db, _db.messages);
  $$OutboxTableTableManager get outbox =>
      $$OutboxTableTableManager(_db, _db.outbox);
  $$FilesTableTableManager get files =>
      $$FilesTableTableManager(_db, _db.files);
  $$SettingsTableTableManager get settings =>
      $$SettingsTableTableManager(_db, _db.settings);
  $$NotePagesTableTableManager get notePages =>
      $$NotePagesTableTableManager(_db, _db.notePages);
  $$NoteOutboxTableTableManager get noteOutbox =>
      $$NoteOutboxTableTableManager(_db, _db.noteOutbox);
  $$NoteCommentsTableTableManager get noteComments =>
      $$NoteCommentsTableTableManager(_db, _db.noteComments);
}
