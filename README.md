#  Unibasket App

A modern Flutter application that connects **customers** with **local vendors** for daily essentials like milk, groceries, and more.  
Designed to make subscriptions, deliveries, and vendor management simple and seamless.

---

## ✨ Features

### 👨‍👩‍👧 Customers
- 📱 OTP-based phone authentication  
- 📍 Location picker with Google Maps  
- 🛒 Browse nearby vendors  
- 📦 Subscribe to products (daily / weekly / monthly)  
- 📊 Track orders and deliveries in a clean dashboard  
- 🔔 Notifications for reminders and updates  

### 🛍️ Vendors
- 📝 Register shop & add product catalog  
- 📍 Manage shop location & delivery slots  
- 📊 Vendor dashboard with orders, subscriptions & deliveries  
- 👥 Manage buyers with detailed analytics  
- 💼 Vendor profile with shop images, description, and contact info  

---

## 🛠️ Tech Stack

- **Frontend**: [Flutter](https://flutter.dev/) (Dart)  
- **Backend**: [Firebase](https://firebase.google.com/)  
  - 🔐 Firebase Auth (Phone OTP)  
  - ☁️ Firestore (Data storage)  
  - 📦 Firebase Storage (Images)  
- **Maps**: Google Maps + Places API  
- **Routing**: [GoRouter](https://pub.dev/packages/go_router)  

---



## 🚀 Getting Started

### Prerequisites
- Flutter SDK (>=3.0.0)
- Firebase project setup
- Google Maps API key enabled

### Setup

```bash
# Clone the repo
git clone https://github.com/your-username/milkman-app.git
cd milkman-app

# Get dependencies
flutter pub get

# Run the app
flutter run
