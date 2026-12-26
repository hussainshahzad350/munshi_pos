import 'dart:io';
import 'package:pos_data/database.dart';
import 'recovery_fixture.dart';

List<String> authenticationSql() => [
  ...recoverySql(),
  File('sql/008_authentication.sql').readAsStringSync(),
];
MunshiDatabase authenticationOpen(File file) => MunshiDatabase(
  file,
  authenticationSql()[0],
  positiveStockMigration: authenticationSql()[1],
  returnsMigration: authenticationSql()[2],
  cashMigration: authenticationSql()[3],
  exchangeMigration: authenticationSql()[4],
  correctionMigration: authenticationSql()[5],
  waiverMigration: authenticationSql()[6],
  authenticationMigration: authenticationSql()[7],
);
