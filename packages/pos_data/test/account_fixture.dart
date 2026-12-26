import 'dart:io';
import 'shop_fixture.dart';

List<String> accountSql() => [
  ...shopSql(),
  File('sql/010_account_setup.sql').readAsStringSync(),
];
