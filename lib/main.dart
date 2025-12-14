// ignore_for_file: avoid_print

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core/firebase_core.dart';

// SCREEN & PROVIDERS
import 'providers/app_provider.dart';
import 'screens/auth_screen.dart';
import 'screens/main_screen.dart';

// SERVICES (PENTING)
import 'services/notification_service.dart';
import 'services/user_service.dart'; // Pastikan ini di-import untuk sync token

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 1. Load Environment Variables
  await dotenv.load(fileName: ".env");

  // 2. Init Supabase
  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL'] ?? '',
    anonKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
  );

  // 3. Init Firebase & Notifikasi
  try {
    // Init Firebase (Menggunakan google-services.json di android/app)
    await Firebase.initializeApp();
    
    // Init Service Notifikasi (Agar bisa dengar suara "Ting!")
    await NotificationService().init();

    // 4. LOGIKA SYNC TOKEN (PENTING)
    // Cek apakah saat ini user sedang login
    final user = Supabase.instance.client.auth.currentUser;
    
    if (user != null) {
      // Jika login, langsung setor token ke database
      print("👤 User terdeteksi login: ${user.email}");
      await UserService().syncFcmToken();
    }

    // Listener: Jika nanti user logout lalu login lagi, init ulang notif & token
    Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
      final AuthChangeEvent event = data.event;
      if (event == AuthChangeEvent.signedIn) {
        print("✅ User baru saja Sign In via Listener");
        await NotificationService().init();
        await UserService().syncFcmToken();
      }
    });

  } catch (e) {
    print("⚠️ Error Init Firebase/Notification: $e");
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Cek status login untuk menentukan halaman awal
    final isLoggedIn = Supabase.instance.client.auth.currentUser != null;

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppProvider()),
      ],
      child: MaterialApp(
        title: 'Laundry3B User',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB)),
          useMaterial3: true,
          textTheme: GoogleFonts.plusJakartaSansTextTheme(),
          scaffoldBackgroundColor: const Color(0xFFF9FAFB),
        ),
        // Jika login -> MainScreen (Home), Jika belum -> AuthScreen (Login)
        home: isLoggedIn ? const MainScreen() : const AuthScreen(),
      ),
    );
  }
}