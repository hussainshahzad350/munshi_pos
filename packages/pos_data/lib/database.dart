import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';

/// SQL-first M0 database; one canonical migration also used by direct SQL tests.
/// Not yet a public multi-feature repository or generated reactive query layer.
class MunshiDatabase extends GeneratedDatabase {
  final int _version;
  final File databaseFile;
  MunshiDatabase(
    File file,
    String freshSchema, {
    String? positiveStockMigration,
    String? returnsMigration,
    String? cashMigration,
    String? exchangeMigration,
    String? correctionMigration,
    String? waiverMigration,
    String? authenticationMigration,
    String? shopSetupMigration,
    String? accountSetupMigration,
    String? catalogueMigration,
    String? savedPriceMigration,
  }) : assert(returnsMigration == null || positiveStockMigration != null),
       databaseFile = file.absolute,
       _version = savedPriceMigration != null
           ? 12
           : catalogueMigration != null
           ? 11
           : accountSetupMigration != null
           ? 10
           : shopSetupMigration != null
           ? 9
           : authenticationMigration != null
           ? 8
           : waiverMigration != null
           ? 7
           : correctionMigration != null
           ? 6
           : exchangeMigration != null
           ? 5
           : cashMigration != null
           ? 4
           : returnsMigration != null
           ? 3
           : positiveStockMigration == null
           ? 1
           : 2,
       super(
         NativeDatabase(
           file,
           setup: (db) {
             db.execute(
               'PRAGMA foreign_keys=ON; PRAGMA busy_timeout=5000; PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL;',
             );
             final version =
                 db.select('PRAGMA user_version').single.values.single as int;
             if (cashMigration != null && returnsMigration == null)
               throw ArgumentError('v3 migration required');
             if (exchangeMigration != null && cashMigration == null)
               throw ArgumentError('v4 migration required');
             if (correctionMigration != null && exchangeMigration == null)
               throw ArgumentError('v5 migration required');
             if (waiverMigration != null && correctionMigration == null)
               throw ArgumentError('v6 migration required');
             if (authenticationMigration != null && waiverMigration == null)
               throw ArgumentError('v7 migration required');
             if (shopSetupMigration != null && authenticationMigration == null)
               throw ArgumentError('v8 migration required');
             if (accountSetupMigration != null && shopSetupMigration == null)
               throw ArgumentError('v9 migration required');
             if (catalogueMigration != null && accountSetupMigration == null)
               throw ArgumentError('v10 migration required');
             if (savedPriceMigration != null && catalogueMigration == null)
               throw ArgumentError('v11 migration required');
             if (version == 0) db.execute(freshSchema);
             if (returnsMigration != null && positiveStockMigration == null)
               throw ArgumentError('v2 migration required');
             if (version >
                 (savedPriceMigration != null
                     ? 12
                     : catalogueMigration != null
                     ? 11
                     : accountSetupMigration != null
                     ? 10
                     : shopSetupMigration != null
                     ? 9
                     : authenticationMigration != null
                     ? 8
                     : waiverMigration != null
                     ? 7
                     : correctionMigration != null
                     ? 6
                     : exchangeMigration != null
                     ? 5
                     : cashMigration != null
                     ? 4
                     : returnsMigration != null
                     ? 3
                     : positiveStockMigration == null
                     ? 1
                     : 2))
               throw StateError('Unsupported database version $version');
             if (positiveStockMigration != null && version < 2) {
               db.execute(positiveStockMigration);
             }
             if (returnsMigration != null && version < 3)
               db.execute(returnsMigration);
             if (cashMigration != null && version < 4)
               db.execute(cashMigration);
             if (exchangeMigration != null && version < 5)
               db.execute(exchangeMigration);
             if (correctionMigration != null && version < 6)
               db.execute(correctionMigration);
             if (waiverMigration != null && version < 7)
               db.execute(waiverMigration);
             if (authenticationMigration != null && version < 8)
               db.execute(authenticationMigration);
             if (shopSetupMigration != null && version < 9)
               db.execute(shopSetupMigration);
             if (accountSetupMigration != null && version < 10)
               db.execute(accountSetupMigration);
             if (catalogueMigration != null && version < 11)
               db.execute(catalogueMigration);
             if (savedPriceMigration != null && version < 12)
               db.execute(savedPriceMigration);
           },
         ),
       );

  @override
  int get schemaVersion => _version;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async =>
        throw StateError('Canonical migration did not initialise database'),
    onUpgrade: (_, from, to) async =>
        throw StateError('No tested migration from $from to $to'),
  );
}
