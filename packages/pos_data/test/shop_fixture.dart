import 'dart:io';
import 'auth_fixture.dart';

List<String> shopSql() => [
  ...authenticationSql(),
  File('sql/009_shop_setup.sql').readAsStringSync(),
];
