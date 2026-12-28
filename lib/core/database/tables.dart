import 'package:drift/drift.dart';

/// Columns every synced table carries (blueprint 4.2).
mixin SyncColumns on Table {
  TextColumn get id => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'idx_journal_entry_date', columns: {#entryDate})
class DailyJournals extends Table with SyncColumns {
  TextColumn get entryDate => text()(); // YYYY-MM-DD
  TextColumn get audioPath => text().nullable()();
  TextColumn get rawTranscript => text().nullable()();
  TextColumn get summaryEvents => text().nullable()();
  TextColumn get goodDeedsJson => text().nullable()();
  TextColumn get moodTag => text().nullable()();
  IntColumn get energyScore => integer().nullable()(); // 1..5
  TextColumn get nextDayPlanJson => text().nullable()();
}

class TasksReminders extends Table with SyncColumns {
  TextColumn get title => text()();
  TextColumn get sourceType => text()(); // journal | voice | bill | decision
  TextColumn get sourceId => text().nullable()();
  DateTimeColumn get dueAt => dateTime()();
  TextColumn get repeatRule => text().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  IntColumn get alarmId => integer().nullable()();
}

@DataClassName('Contact')
@TableIndex(name: 'idx_contacts_normalized_name', columns: {#normalizedName})
class Contacts extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get normalizedName => text()();
  TextColumn get phone => text().nullable()();
}

@DataClassName('LedgerEntry')
@TableIndex(name: 'idx_ledger_contact', columns: {#contactId})
class LedgerEntries extends Table with SyncColumns {
  TextColumn get contactName => text()();
  TextColumn get contactId => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get entryType => text()(); // lena | dena | expense
  IntColumn get amount => integer()(); // paise
  TextColumn get category => text().nullable()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get txnDate => dateTime()();
}

class VaultDocuments extends Table with SyncColumns {
  TextColumn get title => text()();
  TextColumn get docType => text()(); // aadhaar|pan|bill|warranty|medical
  TextColumn get encryptedFilePath => text()();
  TextColumn get ocrText => text().nullable()();
  DateTimeColumn get expiryDate => dateTime().nullable()();
  TextColumn get tagsJson => text().nullable()();
}

class Decisions extends Table with SyncColumns {
  TextColumn get title => text()();
  TextColumn get dilemmaText => text()();
  TextColumn get optionsJson => text()();
  TextColumn get criteriaWeightsJson => text()();
  TextColumn get scoresMatrixJson => text()();
  TextColumn get horizon1yrNote => text().nullable()();
  TextColumn get horizon5yrNote => text().nullable()();
  TextColumn get blindSpotsJson => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('open'))();
  DateTimeColumn get reviewDueAt => dateTime().nullable()();
}

@DataClassName('SyncQueueItem')
class SyncQueue extends Table {
  IntColumn get queueId => integer().autoIncrement()();
  // "tableName" is already a drift member, hence the explicit column name.
  TextColumn get targetTable => text().named('table_name')();
  TextColumn get recordId => text()();
  TextColumn get operation => text()(); // UPSERT | DELETE
  TextColumn get payloadJson => text()();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
}
