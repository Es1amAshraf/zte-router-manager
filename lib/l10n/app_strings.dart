import 'package:flutter/material.dart';

class AppStrings {
  final bool isAr;
  const AppStrings(this.isAr);

  String t(String en, String ar) => isAr ? ar : en;
  TextDirection get direction => isAr ? TextDirection.rtl : TextDirection.ltr;
}
