// // core/services/notification_service.dart
// import 'package:firebase_messaging/firebase_messaging.dart';
// //import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// import 'package:permission_handler/permission_handler.dart';
// import 'dart:io';
// import 'package:timezone/timezone.dart' as tz;
//
// class NotificationService {
//   static final FirebaseMessaging _firebaseMessaging =
//       FirebaseMessaging.instance;
//   // static final FlutterLocalNotificationsPlugin _localNotifications =
//   //     FlutterLocalNotificationsPlugin();
//
//   static Future<void> initialize() async {
//     // Request permissions
//     await _requestPermissions();
//
//     // Initialize local notifications
//     await _initializeLocalNotifications();
//
//     // Initialize Firebase messaging
//     await _initializeFirebaseMessaging();
//
//     // Handle background messages
//     FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
//   }
//
//   static Future<void> _requestPermissions() async {
//     if (Platform.isIOS) {
//       await _firebaseMessaging.requestPermission(
//         alert: true,
//         announcement: false,
//         badge: true,
//         carPlay: false,
//         criticalAlert: false,
//         provisional: false,
//         sound: true,
//       );
//     }
//
//     // Request notification permission for Android 13+
//     if (Platform.isAndroid) {
//       await Permission.notification.request();
//     }
//   }
//
//   // static Future<void> _initializeLocalNotifications() async {
//   //   const AndroidInitializationSettings initializationSettingsAndroid =
//   //       AndroidInitializationSettings('@mipmap/ic_launcher');
//   //
//   //   const DarwinInitializationSettings initializationSettingsIOS =
//   //       DarwinInitializationSettings(
//   //         requestAlertPermission: true,
//   //         requestBadgePermission: true,
//   //         requestSoundPermission: true,
//   //       );
//   //
//   //   const InitializationSettings initializationSettings =
//   //       InitializationSettings(
//   //         android: initializationSettingsAndroid,
//   //         iOS: initializationSettingsIOS,
//   //       );
//   //
//   //   await _localNotifications.initialize(
//   //     initializationSettings,
//   //     onDidReceiveNotificationResponse: _onNotificationTapped,
//   //   );
//   // }
//
//   static Future<void> _initializeFirebaseMessaging() async {
//     // Get FCM token
//     String? token = await _firebaseMessaging.getToken();
//     print('FCM Token: $token');
//
//     // Handle foreground messages
//     FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
//
//     // Handle notification taps when app is in background
//     FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);
//
//     // Handle notification tap when app is terminated
//     RemoteMessage? initialMessage = await _firebaseMessaging
//         .getInitialMessage();
//     if (initialMessage != null) {
//       _handleNotificationTap(initialMessage);
//     }
//   }
//
//   static Future<void> _handleForegroundMessage(RemoteMessage message) async {
//     print('Received foreground message: ${message.messageId}');
//
//     // Show local notification when app is in foreground
//     await showLocalNotification(
//       title: message.notification?.title ?? 'New Message',
//       body: message.notification?.body ?? '',
//       payload: message.data.toString(),
//     );
//   }
//
//   static void _handleNotificationTap(RemoteMessage message) {
//     print('Notification tapped: ${message.messageId}');
//
//     // Handle navigation based on notification data
//     final data = message.data;
//     if (data.containsKey('type')) {
//       switch (data['type']) {
//         case 'delivery_update':
//           // Navigate to delivery details
//           break;
//         case 'new_subscription':
//           // Navigate to subscription details
//           break;
//         case 'payment_reminder':
//           // Navigate to payment screen
//           break;
//         default:
//           // Navigate to notifications screen
//           break;
//       }
//     }
//   }
//
//   static void _onNotificationTapped(NotificationResponse response) {
//     print('Local notification tapped: ${response.payload}');
//     // Handle local notification tap
//   }
//
//   static Future<void> showLocalNotification({
//     required String title,
//     required String body,
//     String? payload,
//     int id = 0,
//   }) async {
//     const AndroidNotificationDetails androidPlatformChannelSpecifics =
//         AndroidNotificationDetails(
//           'local_marketplace_channel',
//           'Local Marketplace',
//           channelDescription: 'Notifications for Local Marketplace app',
//           importance: Importance.max,
//           priority: Priority.high,
//           showWhen: true,
//           icon: '@mipmap/ic_launcher',
//         );
//
//     const DarwinNotificationDetails iOSPlatformChannelSpecifics =
//         DarwinNotificationDetails(
//           presentAlert: true,
//           presentBadge: true,
//           presentSound: true,
//         );
//
//     const NotificationDetails platformChannelSpecifics = NotificationDetails(
//       android: androidPlatformChannelSpecifics,
//       iOS: iOSPlatformChannelSpecifics,
//     );
//
//     await _localNotifications.show(
//       id,
//       title,
//       body,
//       platformChannelSpecifics,
//       payload: payload,
//     );
//   }
//
//   static Future<void> scheduleNotification({
//     required String title,
//     required String body,
//     required DateTime scheduledTime,
//     String? payload,
//     int id = 0,
//   }) async {
//     const AndroidNotificationDetails androidPlatformChannelSpecifics =
//         AndroidNotificationDetails(
//           'scheduled_notifications',
//           'Scheduled Notifications',
//           channelDescription: 'Scheduled notifications for deliveries',
//           importance: Importance.max,
//           priority: Priority.high,
//         );
//
//     const DarwinNotificationDetails iOSPlatformChannelSpecifics =
//         DarwinNotificationDetails();
//
//     const NotificationDetails platformChannelSpecifics = NotificationDetails(
//       android: androidPlatformChannelSpecifics,
//       iOS: iOSPlatformChannelSpecifics,
//     );
//
//     await _localNotifications.zonedSchedule(
//       id,
//       title,
//       body,
//       tz.TZDateTime.from(scheduledTime, tz.local), // ✅ Convert DateTime -> tz
//       platformChannelSpecifics,
//       payload: payload,
//       // uiLocalNotificationDateInterpretation:
//       //     UILocalNotificationDateInterpretation.absoluteTime,
//       androidScheduleMode:
//           AndroidScheduleMode.exactAllowWhileIdle, // ✅ Required now
//       matchDateTimeComponents: null, // optional, remove if not repeating
//     );
//   }
//
//   static Future<void> cancelNotification(int id) async {
//     await _localNotifications.cancel(id);
//   }
//
//   static Future<void> cancelAllNotifications() async {
//     await _localNotifications.cancelAll();
//   }
//
//   static Future<String?> getFCMToken() async {
//     return await _firebaseMessaging.getToken();
//   }
//
//   static Future<void> subscribeToTopic(String topic) async {
//     await _firebaseMessaging.subscribeToTopic(topic);
//   }
//
//   static Future<void> unsubscribeFromTopic(String topic) async {
//     await _firebaseMessaging.unsubscribeFromTopic(topic);
//   }
//
//   // Vendor-specific notifications
//   static Future<void> notifyCustomersAboutDeliveryUpdate({
//     required String vendorId,
//     required String message,
//     required List<String> customerTokens,
//   }) async {
//     // This would typically be done from your backend
//     // Here's the structure for reference
//     final notificationData = {
//       'title': 'Delivery Update',
//       'body': message,
//       'type': 'delivery_update',
//       'vendorId': vendorId,
//       'timestamp': DateTime.now().millisecondsSinceEpoch,
//     };
//
//     // Send to multiple tokens (implement in backend)
//     print('Sending notification to ${customerTokens.length} customers');
//   }
//
//   // Customer-specific notifications
//   static Future<void> notifyDeliveryStatus({
//     required String customerId,
//     required String vendorName,
//     required String productName,
//     required String status,
//   }) async {
//     String title = 'Delivery Update';
//     String body = '';
//
//     switch (status) {
//       case 'out_for_delivery':
//         body = '$vendorName is on the way with your $productName';
//         break;
//       case 'delivered':
//         body = 'Your $productName has been delivered by $vendorName';
//         break;
//       case 'missed':
//         body = 'Delivery missed for $productName from $vendorName';
//         break;
//       default:
//         body = 'Status update for your $productName delivery';
//     }
//
//     await showLocalNotification(
//       title: title,
//       body: body,
//       payload: 'delivery_status_$customerId',
//     );
//   }
//
//   // Schedule daily delivery reminders
//   static Future<void> scheduleDeliveryReminders({
//     required String customerId,
//     required List<Map<String, dynamic>> deliveries,
//   }) async {
//     for (int i = 0; i < deliveries.length; i++) {
//       final delivery = deliveries[i];
//       final scheduledTime = DateTime.parse(delivery['scheduledDateTime']);
//
//       // Schedule reminder 30 minutes before delivery
//       final reminderTime = scheduledTime.subtract(const Duration(minutes: 30));
//
//       if (reminderTime.isAfter(DateTime.now())) {
//         await scheduleNotification(
//           id: delivery['id'].hashCode,
//           title: 'Upcoming Delivery',
//           body: '${delivery['productName']} delivery in 30 minutes',
//           scheduledTime: reminderTime,
//           payload: 'delivery_reminder_${delivery['id']}',
//         );
//       }
//     }
//   }
// }
//
// // Background message handler (must be top-level function)
// @pragma('vm:entry-point')
// Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
//   print('Handling background message: ${message.messageId}');
//
//   // Handle background notification
//   await NotificationService.showLocalNotification(
//     title: message.notification?.title ?? 'New Message',
//     body: message.notification?.body ?? '',
//     payload: message.data.toString(),
//   );
// }
