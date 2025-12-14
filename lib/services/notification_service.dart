// lib/services/notification_service.dart

// ignore_for_file: avoid_print, unused_import, prefer_const_constructors, unnecessary_brace_in_string_interps

import 'dart:convert';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../screens/orders_screen.dart'; 
import '../screens/tracking_screen.dart'; 

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  print("Handling a background message: ${message.messageId}");
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  // ID Channel harus beda dari sebelumnya jika ganti suara
  static const String channelId = 'user_laundry_updates_v3'; 
  static const String channelName = 'Update Status Laundry';

  Future<void> init() async {
    // 1. Request Permission (Wajib untuk Android 13+)
    NotificationSettings settings = await _firebaseMessaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus != AuthorizationStatus.authorized) {
      print('User declined or has not accepted permission');
      return;
    }

    // 2. Setup Local Notification (Android)
    // Pastikan icon 'logo_notif' ada di folder drawable, kalau tidak pakai 'mipmap/ic_launcher'
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@drawable/logo_notif'); 

    // Setup iOS (Standar)
    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
      requestSoundPermission: true,
      requestBadgePermission: true,
      requestAlertPermission: true,
    );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    // 3. Setup Channel Android dengan Suara Custom
    // Pastikan file 'notifikasi.mp3' ada di android/app/src/main/res/raw/
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      channelId,
      channelName,
      description: 'Notifikasi update status cucian dan kurir',
      importance: Importance.max,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('notifikasi'), // Nama file tanpa .mp3
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    // 4. Listeners (Mendengarkan Pesan)
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Saat aplikasi dibuka (Foreground)
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print("Pesan masuk (Foreground): ${message.notification?.title}");
      _showLocalNotification(message);
    });

    // Saat notifikasi diklik dari background
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      print("Notifikasi diklik (Background)!");
      _handleNavigation(message.data);
    });

    // Saat aplikasi dibuka dari keadaan mati (Terminated)
    final initialMessage = await _firebaseMessaging.getInitialMessage();
    if (initialMessage != null) {
      print("Aplikasi dibuka dari Notifikasi (Terminated)");

      _logExperimentData(initialMessage, "TERMINATED");

      Future.delayed(const Duration(seconds: 2), () {
        _handleNavigation(initialMessage.data);
      });
    }
  }

  // --- TAMPILKAN NOTIFIKASI DI LAYAR ---
  Future<void> _showLocalNotification(RemoteMessage message) async {

    _logExperimentData(message, "FOREGROUND");

    RemoteNotification? notification = message.notification;
    AndroidNotification? android = message.notification?.android;

    if (notification != null && android != null) {
      await _localNotifications.show(
        notification.hashCode,
        notification.title,
        notification.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            icon: '@drawable/logo_notif', // Sesuaikan icon
            importance: Importance.max,
            priority: Priority.high,
            playSound: true,
            // PENTING: Suara Custom
            sound: const RawResourceAndroidNotificationSound('notifikasi'),
            color: const Color(0xFF00A8E8), // Warna branding biru
          ),
          iOS: const DarwinNotificationDetails(
            presentSound: true,
          ),
        ),
        payload: json.encode(message.data),
      );
    }
  }

  void _logExperimentData(RemoteMessage message, String appState) {
    final now = DateTime.now();
    final sentTime = message.sentTime;

    print("\n========= 🧪 DATA EKSPERIMEN ($appState) =========");
    print("⏰ Waktu Kirim (Server FCM) : $sentTime");
    print("⏰ Waktu Terima (HP User)   : $now");

    if (sentTime != null) {
      final difference = now.difference(sentTime).inMilliseconds;
      print("⚡ SELISIH WAKTU (LATENSI)  : ${difference} ms ($difference milidetik)");
      
      if (difference < 1000) {
        print("✅ Analisis: Sangat Cepat (Realtime)");
      } else if (difference < 5000) {
        print("⚠️ Analisis: Normal (Ada sedikit delay jaringan)");
      } else {
        print("❌ Analisis: Lambat (Mungkin efek Doze Mode/Hemat Baterai)");
      }
    } else {
      print("⚠️ Tidak ada data waktu kirim dari server.");
    }
    print("==================================================\n");
  }

  // --- HANDLE KLIK NOTIFIKASI ---
  static void _onNotificationTap(NotificationResponse details) {
    if (details.payload != null) {
      try {
        final data = json.decode(details.payload!);
        _instance._handleNavigation(data);
      } catch (e) {
        print("Error parsing payload: $e");
      }
    }
  }

  // --- LOGIKA NAVIGASI PINTAR ---
  void _handleNavigation(Map<String, dynamic> data) {
    print("Navigasi dengan data: $data");
    
    String? orderId = data['order_id'];
    String? status = data['status'];

    if (orderId != null) {
      if (status == 'delivery' || status == 'pickup') {
        print("🛵 Mengarahkan ke Peta Tracking untuk Order $orderId");
        
        // PENTING: Arahkan ke TrackingScreen yang baru kita buat
        Get.to(() => TrackingScreen(orderId: orderId)); 
        
      } else {
        // Status lain (cuci/selesai) ke Detail atau List
        Get.to(() => const OrdersScreen());
      }
    }
  }

  // --- HELPER: AMBIL TOKEN ---
  Future<String?> getFcmToken() async {
    return await _firebaseMessaging.getToken();
  }
}