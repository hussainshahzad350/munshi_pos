import 'dart:io';
import 'account_fixture.dart';

List<String> catalogueSql() => [
  ...accountSql(),
  File('sql/011_catalogue.sql').readAsStringSync(),
];
