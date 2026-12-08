import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
///
/// Example:
/// ```dart
/// import 'firebase_options.dart';
/// // ...
/// await Firebase.initializeApp(
///   options: DefaultFirebaseOptions.currentPlatform,
/// );
/// ```
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDRUW17iqb1T3ooY2j2TLYxuwbJoryfiuY',
    appId: '1:900449015045:web:e6c09b196adedaafa0536c',
    messagingSenderId: '900449015045',
    projectId: 'velora-chat-b8232',
    authDomain: 'velora-chat-b8232.firebaseapp.com',
    storageBucket: 'velora-chat-b8232.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAEwtDNDKKAF84mL-KFnswN6WSDUTvMcmQ',
    appId: '1:900449015045:android:9a930317eb2240f0a0536c',
    messagingSenderId: '900449015045',
    projectId: 'velora-chat-b8232',
    storageBucket: 'velora-chat-b8232.firebasestorage.app',
    databaseURL:
    'https://velora-chat-b8232-default-rtdb.asia-southeast1.firebasedatabase.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyACW-xFY1vBpSYyYiJGVkOfTkjcnrKavMI',
    appId: '1:900449015045:ios:0b1efddb8d8379a4a0536c',
    messagingSenderId: '900449015045',
    projectId: 'velora-chat-b8232',
    storageBucket: 'velora-chat-b8232.firebasestorage.app',
    iosBundleId: 'com.example.whatappApp',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyACW-xFY1vBpSYyYiJGVkOfTkjcnrKavMI',
    appId: '1:900449015045:ios:0b1efddb8d8379a4a0536c',
    messagingSenderId: '900449015045',
    projectId: 'velora-chat-b8232',
    storageBucket: 'velora-chat-b8232.firebasestorage.app',
    iosBundleId: 'com.example.whatappApp',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyDRUW17iqb1T3ooY2j2TLYxuwbJoryfiuY',
    appId: '1:900449015045:web:7d4cb70eb67c4b59a0536c',
    messagingSenderId: '900449015045',
    projectId: 'velora-chat-b8232',
    authDomain: 'velora-chat-b8232.firebaseapp.com',
    storageBucket: 'velora-chat-b8232.firebasestorage.app',
  );
}
