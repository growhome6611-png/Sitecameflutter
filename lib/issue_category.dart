import 'package:flutter/material.dart';
String issueCategory(Map pin)=>const ['safety','quality'].contains(pin['issueType'])?pin['issueType'] as String:'unclassified';
String issueTypeLabel(String type)=>switch(type){'safety'=>'Lỗi an toàn','quality'=>'Lỗi chất lượng',_=>'Chưa phân loại'};
Color issueTypeColor(String type)=>switch(type){'safety'=>const Color(0xffd9262b),'quality'=>const Color(0xff174a87),_=>const Color(0xff64748b)};
Color issueColor(Map pin)=>issueTypeColor(issueCategory(pin));
