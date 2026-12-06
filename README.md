# RestroPOS

Restaurant POS and billing app built with Flutter and Firebase.

## Links

- **Web app:** https://restro-pos-oihu.web.app
- **Android app (APK):** https://github.com/HitZzZz/restro_pos/raw/apk/RestroPOS.apk
  - For older 32-bit phones: https://github.com/HitZzZz/restro_pos/raw/apk/RestroPOS-older-phones.apk
  - Open the link on the phone, download, and allow "Install unknown apps" when asked.

## Features

- Tables and takeaway orders, KOT printing
- Bills with CGST/SGST, discounts (percent or flat) and round off
- Customers by mobile number, visits and spend
- Send bills on WhatsApp, SMS or email with an online bill link (can be turned off in Manage → Bill details)
- Print 80 mm receipts, save bill PDFs
- Cancel settled bills with a reason
- Reports with date filters, export to Excel and PDF
- Menu, categories, tables and restaurant details (GSTIN, FSSAI, address)
- Works offline; light and dark mode

## Project layout

- `lib/models.dart` – menu items, tickets, bills, discounts, restaurant details
- `lib/state/` – `PosStore` (app state) and the sales report
- `lib/data/` – `FirestoreBackend` and an in-memory backend for the demo and tests
- `lib/screens/`, `lib/widgets/` – UI
- `lib/export/` – Excel, PDF report, receipt and KOT
- `firestore.rules` – Firestore security rules

## Build and run

Requires Flutter 3.24.

```
flutter test
flutter run -d chrome                       # real app (Firebase)
flutter run -d chrome -t lib/main_demo.dart # demo with sample menu, no sign-in
```

Web release (delete `.dart_tool/flutter_build` first if a plugin was added):

```
flutter build web --release --pwa-strategy=none --output build/web_app
firebase deploy --only hosting
```

Android release:

```
flutter build apk --release --split-per-abi
```

Gradle needs Java 17 or newer (Android Studio's bundled JBR works). On Windows, if the build fails with
"Unable to establish loopback connection", set
`JAVA_TOOL_OPTIONS=-Djdk.net.unixdomain.tmpdir=<a folder without spaces>`.
