import 'package:flutter/material.dart';

import 'package:djobs/artisan/screens/profile/edit_work_screen.dart';

/// "My skills" opens the same trades & skills editor as "My work".
class MySkillsScreen extends StatelessWidget {
  const MySkillsScreen({super.key});

  @override
  Widget build(BuildContext context) => const EditWorkScreen();
}
