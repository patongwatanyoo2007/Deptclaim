import 'package:flutter/widgets.dart';

String appText(BuildContext context, String thai, String english) {
  return Localizations.localeOf(context).languageCode == 'en' ? english : thai;
}
