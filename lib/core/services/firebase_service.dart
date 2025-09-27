// lib/core/services/firebase_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'dart:async';
import 'dart:io';

class FirebaseService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseStorage _storage = FirebaseStorage.instance;

  // ----------------- AUTH -----------------
  static Future<String> sendOTP(String phoneNumber) async {
    final completer = Completer<String>();

    await _auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      verificationCompleted: (PhoneAuthCredential credential) async {
        try {
          await _auth.signInWithCredential(credential);
          if (!completer.isCompleted) completer.complete('');
        } catch (e) {
          if (!completer.isCompleted) completer.completeError(e);
        }
      },
      verificationFailed: (FirebaseAuthException e) {
        if (!completer.isCompleted) completer.completeError(e);
      },
      codeSent: (String verificationId, int? resendToken) {
        if (!completer.isCompleted) completer.complete(verificationId);
      },
      codeAutoRetrievalTimeout: (String verificationId) {
        if (!completer.isCompleted) completer.complete(verificationId);
      },
      timeout: const Duration(seconds: 60),
    );

    return completer.future;
  }

  static Future<UserCredential> verifyOTP(String verificationId, String otp) async {
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: otp,
    );
    return await _auth.signInWithCredential(credential);
  }

  static Future<void> signOut() async => _auth.signOut();

  static User? getCurrentUser() => _auth.currentUser;

  static Stream<User?> authStateChanges() => _auth.authStateChanges();

  // ----------------- USERS -----------------
  static Future<void> createUser(String userId, Map<String, dynamic> userData) {
    return _firestore.collection('users').doc(userId).set(userData, SetOptions(merge: true));
  }

  static Future<DocumentSnapshot> getUser(String userId) {
    return _firestore.collection('users').doc(userId).get();
  }

  static Future<void> updateUser(String userId, Map<String, dynamic> userData) {
    return _firestore.collection('users').doc(userId).update(userData);
  }

  // ----------------- VENDORS -----------------
  static Future<void> createVendor(String vendorId, Map<String, dynamic> vendorData) {
    return _firestore.collection('vendors').doc(vendorId).set(vendorData, SetOptions(merge: true));
  }

  static Future<DocumentSnapshot> getVendor(String vendorId) {
    return _firestore.collection('vendors').doc(vendorId).get();
  }

  static Future<void> updateVendor(String vendorId, Map<String, dynamic> vendorData) {
    return _firestore.collection('vendors').doc(vendorId).update(vendorData);
  }
  //
  // static Future<QuerySnapshot> getVendorsNearby(double latitude, double longitude, double radiusKm) {
  //   // Replace with GeoFlutterFire for real geoqueries
  //   return _firestore.collection('vendors').where('isActive', isEqualTo: true).get();
  // }
  //
  // // core/services/firebase_service.dart (or wherever your method lives)

  /// Fetch active vendors and return all docs; filter client-side for category/search.
  static Future<List<QueryDocumentSnapshot>> getActiveVendors() async {
    final qs = await _firestore
        .collection('vendors')
        .where('isActive', isEqualTo: true)
        .get();
    return qs.docs;
  }



  // ----------------- PRODUCTS -----------------
  static Future<void> createProduct(String productId, Map<String, dynamic> productData) {
    return _firestore.collection('products').doc(productId).set(productData, SetOptions(merge: true));
  }

  /// Create or update a product in vendor subcollection
  static Future<void> createVendorProduct(
      String vendorId,
      String productId,
      Map<String, dynamic> productData, {
        bool alsoCreateTopLevel = true,
      }) async {
    final vendorProductRef =
    _firestore.collection('vendors').doc(vendorId).collection('products').doc(productId);

    await vendorProductRef.set(productData, SetOptions(merge: true));

    if (alsoCreateTopLevel) {
      final productRef = _firestore.collection('products').doc(productId);
      await productRef.set(productData, SetOptions(merge: true));
    }

    // maintain array of productIds on vendor doc
    final vendorDocRef = _firestore.collection('vendors').doc(vendorId);
    await vendorDocRef.set({
      'products': FieldValue.arrayUnion([productId]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Stream<QuerySnapshot> streamVendorProducts(String vendorId) {
    return _firestore
        .collection('vendors')
        .doc(vendorId)
        .collection('products')
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  static Future<DocumentSnapshot> getVendorProduct(String vendorId, String productId) {
    return _firestore.collection('vendors').doc(vendorId).collection('products').doc(productId).get();
  }

  static Future<void> deleteVendorProduct(String vendorId, String productId) async {
    await _firestore.collection('vendors').doc(vendorId).collection('products').doc(productId).delete();
    await _firestore.collection('vendors').doc(vendorId).update({
      'products': FieldValue.arrayRemove([productId]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ----------------- DELIVERIES -----------------
  static Stream<QuerySnapshot> streamVendorDeliveries(String vendorId, String dateKey) {
    // expects deliveries under vendors/{vendorId}/deliveries/{deliveryId}
    return _firestore
        .collection('vendors')
        .doc(vendorId)
        .collection('deliveries')
        .where('date', isEqualTo: dateKey)
        .orderBy('createdAt', descending: false)
        .snapshots();
  }

  static Future<void> createDelivery(String vendorId, String deliveryId, Map<String, dynamic> data) {
    return _firestore
        .collection('vendors')
        .doc(vendorId)
        .collection('deliveries')
        .doc(deliveryId)
        .set(data, SetOptions(merge: true));
  }

  // ----------------- SUBSCRIPTIONS -----------------
  static Future<void> createSubscription(String subscriptionId, Map<String, dynamic> data) {
    return _firestore.collection('subscriptions').doc(subscriptionId).set(data);
  }

  static Future<QuerySnapshot> getCustomerSubscriptions(String customerId) {
    return _firestore
        .collection('subscriptions')
        .where('customerId', isEqualTo: customerId)
        .where('status', isEqualTo: 'active')
        .get();
  }

  static Future<QuerySnapshot> getVendorSubscriptions(String vendorId) {
    return _firestore
        .collection('subscriptions')
        .where('vendorId', isEqualTo: vendorId)
        .where('status', isEqualTo: 'active')
        .get();
  }

  // ----------------- NOTIFICATIONS -----------------
  static Future<void> createNotification(Map<String, dynamic> notificationData) {
    return _firestore.collection('notifications').add(notificationData);
  }

  static Stream<QuerySnapshot> listenToNotifications(String userId) {
    return _firestore
        .collection('notifications')
        .where('recipientIds', arrayContains: userId)
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots();
  }

  static Future<void> markNotificationAsRead(String notificationId) {
    return _firestore.collection('notifications').doc(notificationId).update({
      'isRead': true,
      'readAt': FieldValue.serverTimestamp(),
    });
  }

  // ----------------- PAYMENTS -----------------
  static Future<void> createPayment(String paymentId, Map<String, dynamic> paymentData) {
    return _firestore.collection('payments').doc(paymentId).set(paymentData);
  }

  static Future<void> updatePaymentStatus(String paymentId, String status) {
    return _firestore.collection('payments').doc(paymentId).update({
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ----------------- STORAGE -----------------
  static Future<String> uploadImage(File imageFile, String path) async {
    final ref = _storage.ref().child(path);
    final uploadTask = ref.putFile(imageFile);
    final snapshot = await uploadTask;
    return snapshot.ref.getDownloadURL();
  }

  static Future<void> deleteImage(String imageUrl) async {
    final ref = _storage.refFromURL(imageUrl);
    await ref.delete();
  }
}