import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:zerotrace/auth_screen/welcome_screen.dart';
import 'package:zerotrace/auth_screen/otp_screen.dart';
import 'package:zerotrace/auth_screen/user_info.dart';
import 'package:zerotrace/screens/homepage.dart';
import 'package:zerotrace/auth_screen/register_screen.dart';
import 'package:zerotrace/screens/settings/settings.dart';
import 'package:zerotrace/features/select_contacts/select_contacts_screen.dart';
import 'package:zerotrace/features/chats/mobile_chat_screen.dart';
import 'firebase_options.dart';
import 'package:zerotrace/screens/settings/AccountPage.dart';
import 'package:zerotrace/screens/settings/edit_profile_screen.dart';
import 'package:zerotrace/features/chats/receiver_profile_screen.dart';
import 'package:firebase_app_check/firebase_app_check.dart';

// Centralized logging function
void log(String message) => debugPrint('[${DateTime.now()}] $message');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await FirebaseAppCheck.instance.activate(
      androidProvider: AndroidProvider.debug,
      appleProvider: AppleProvider.debug,
    );
  } catch (e) {
    print('Firebase initialization failed: $e');
  }
  runApp(
    const ProviderScope(
      child: MyApp(),
    ),
  );
}

Future<bool> _setUserOnlineStatus() async {
  User? user = FirebaseAuth.instance.currentUser;
  try {
    if (user != null) {
      try {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'isOnline': true,
          'lastSeen': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        print('Failed to set online status: $e');
      }
    }
    return true;
  } catch (e) {
    print('Unexpected error in _setUserOnlineStatus: $e');
    return false;
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  _MyAppState createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final userDoc =
      FirebaseFirestore.instance.collection('users').doc(user.uid);
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.detached) {
        userDoc.set({
          'isOnline': false,
          'lastSeen': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)).catchError(
                (e) => print('Failed to set offline status: $e'));
      } else if (state == AppLifecycleState.resumed) {
        userDoc.set({
          'isOnline': true,
          'lastSeen': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)).catchError(
                (e) => print('Failed to set online status: $e'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: "ZeroTrace",
      theme: ThemeData.dark(),
      home: FutureBuilder<bool>(
        future: _setUserOnlineStatus(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError || (snapshot.hasData && !snapshot.data!)) {
            return Scaffold(
              body: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Failed to initialize app.',
                      style: TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(builder: (_) => const MyApp()),
                        );
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          return _handleAuthState();
        },
      ),
      routes: {
        WelcomeScreen.routeName: (context) => const WelcomeScreen(),
        RegisterScreen.routeName: (context) => const RegisterScreen(),
        OtpScreen.routeName: (context) {
          final args = ModalRoute.of(context)?.settings.arguments as String?;
          return OtpScreen(verificationId: args ?? "");
        },
        UserInfoScreen.routeName: (context) => const UserInfoScreen(),
        HomePage.routeName: (context) => HomePage(),
        SettingsPage.routeName: (context) => SettingsPage(),
        AccountPage.routeName: (context) => const AccountPage(),
        SelectContactsScreen.routeName: (context) =>
        const SelectContactsScreen(),
        EditProfileScreen.routeName: (context) => const EditProfileScreen(),
        ReceiverProfileScreen.routeName: (context) => ReceiverProfileScreen(
          receiverUid: (ModalRoute.of(context)?.settings.arguments
          as Map<String, dynamic>?)?['receiverUid'] ??
              '',
        ),
      },
      onGenerateRoute: (settings) {
        if (settings.name == MobileChatScreen.routeName) {
          final args = settings.arguments as Map<String, dynamic>? ?? {};
          return MaterialPageRoute(
            builder: (context) => MobileChatScreen(
              name: args['name'] ?? 'Unknown',
              uid: args['uid'] ?? '',
              profilePic: args['profilePic'] ?? '',
              isGroupChat: args['isGroupChat'] ?? false,
              phoneNumber: args['phoneNumber'] ?? 'N/A',
              messageId: args['messageId'] ?? '',
            ),
          );
        }
        return null;
      },
    );
  }

  Widget _handleAuthState() {
    final user = FirebaseAuth.instance.currentUser;
    return user != null ? HomePage() : const WelcomeScreen();
  }
}