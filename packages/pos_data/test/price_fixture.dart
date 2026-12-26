import 'dart:io';
import 'catalogue_fixture.dart';

List<String> priceSql() => [
  ...catalogueSql(),
  File('sql/012_saved_prices.sql').readAsStringSync(),
];
