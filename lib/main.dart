import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'tuner/tuner_vm.dart';
import 'tuner/tuner_view.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => TunerViewModel()..initialize(),
      child: MaterialApp(
        title: 'G-String Guitar Tuner',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF27AE60),
            brightness: Brightness.dark,
          ),
          scaffoldBackgroundColor: const Color(0xFF0D0F12),
        ),
        home: const TunerView(),
      ),
    );
  }
}