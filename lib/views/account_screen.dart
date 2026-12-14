import 'package:flutter/material.dart';

import '../core/app_localization.dart';
import '../core/app_theme.dart';


class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // TODO: implement build
    final l = context.l10n;
    final p = context.palette;

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: AppColors.emerald,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          l.settingsAccount,
          style: const TextStyle(fontSize: 20,fontWeight: FontWeight.w300),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            l.accountScreenEmpty,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.textSoft,
              fontSize: 17,
              height: 1.5,
            ),
          ),

        ),
      ),
    );
  }
}