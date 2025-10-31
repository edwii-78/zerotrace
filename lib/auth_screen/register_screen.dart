import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerotrace/auth_screen/auth_controller.dart';
import 'package:country_picker/country_picker.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:zerotrace/auth_screen/user_info.dart';
import 'package:zerotrace/auth_screen/widgets/custom_button.dart';
import 'package:flutter/scheduler.dart'; // Added for addPostFrameCallback

class RegisterScreen extends ConsumerStatefulWidget {
  static const String routeName = "/register";

  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController phoneController = TextEditingController();
  Country? selectedCountry;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  bool isLoading = false; // Added loading state

  bool _isAnimationControllerDisposed = false;

  @override
  void initState() {
    super.initState();
    // Initialize animation controller
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..forward();

    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutBack),
    );
  }

  @override
  void dispose() {
    _isAnimationControllerDisposed = true; // Mark controller as disposed
    _animationController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  void _safeForwardAnimation() {
    if (!_isAnimationControllerDisposed && !_animationController.isAnimating && mounted) {
      _animationController.forward();
    }
  }

  void _safeReverseAnimation() {
    if (!_isAnimationControllerDisposed && _animationController.isAnimating && mounted) {
      _animationController.reverse();
    }
  }

  void pickCountry() {
    showCountryPicker(
      context: context,
      countryListTheme: const CountryListThemeData(
        bottomSheetHeight: 550,
        backgroundColor: Colors.black,
        textStyle: TextStyle(color: Colors.white),
      ),
      onSelect: (Country country) {
        setState(() {
          selectedCountry = country;
        });
      },
    );
  }

  Future<void> sendPhoneNumber() async { // Made async for try-catch
    String phoneNumber = phoneController.text.trim();
    if (selectedCountry != null && phoneNumber.isNotEmpty) {
      setState(() => isLoading = true); // Show loading state
      try {
        _safeReverseAnimation();
        ref.read(authControllerProvider).signInWithPhone(
              context,
              '+${selectedCountry!.phoneCode}$phoneNumber',
            );
        // Navigation typically happens via AuthRepository callback, not here
      } catch (e) {
        if (mounted) {
          showSnackBar(
            context: context,
            content: 'Failed to send OTP: $e. Please check your network and try again.',
          );
        }
      } finally {
        if (mounted) {
          setState(() => isLoading = false); // Reset loading state
          SchedulerBinding.instance.addPostFrameCallback((_) {
            if (mounted) _safeForwardAnimation();
          });
        }
      }
    } else {
      if (mounted) {
        showSnackBar(context: context, content: 'Please enter your phone number');
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => isLoading = true); // Show loading state
    try {
      final GoogleSignIn googleSignIn = GoogleSignIn(
        signInOption: SignInOption.standard,
      );

      await googleSignIn.signOut();
      final GoogleSignInAccount? googleUser = await googleSignIn.signIn();

      if (googleUser == null) {
        if (mounted) {
          showSnackBar(context: context, content: 'Google Sign-In cancelled');
        }
        return;
      }

      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;

      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      UserCredential userCredential = await FirebaseAuth.instance.signInWithCredential(credential);

      if (!mounted) return;

      _safeReverseAnimation();
      Navigator.pushReplacementNamed(
        context,
        UserInfoScreen.routeName,
      );
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _safeForwardAnimation();
      });
    } catch (e) {
      print("Google Sign-In Error: $e");
      if (mounted) {
        showSnackBar(context: context, content: "Google Sign-In failed: $e");
      }
    } finally {
      if (mounted) {
        setState(() => isLoading = false); // Reset loading state
      }
    }
  }

  void showSnackBar({required BuildContext context, required String content}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(content, style: const TextStyle(color: Colors.white)),
        backgroundColor: Colors.blueAccent,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(10),
        animation: CurvedAnimation(
          parent: _animationController,
          curve: Curves.easeIn,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 35,
              right: 35,
              top: 25,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Simplified Animated Image (blends with black background)
                FadeTransition(
                  opacity: _fadeAnimation,
                  child: ScaleTransition(
                    scale: _scaleAnimation,
                    child: Image.asset(
                      "assets/image2.jpg",
                      height: 200,
                      fit: BoxFit.contain, // Maintain aspect ratio
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                // Animated Register Text
                FadeTransition(
                  opacity: _fadeAnimation,
                  child: const Text(
                    "Register",
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Animated Instruction Text
                FadeTransition(
                  opacity: _fadeAnimation,
                  child: const Text(
                    "Enter your phone number to receive a verification code.",
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white70,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 20),
                // Animated TextFormField
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  child: TextFormField(
                    cursorColor: Colors.blueAccent,
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                    decoration: InputDecoration(
                      hintText: "Enter phone number",
                      hintStyle: TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 15,
                        color: Colors.grey.shade600,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Colors.white24),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Colors.blueAccent),
                      ),
                      prefixIcon: InkWell(
                        onTap: pickCountry,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12.0, vertical: 8.0),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (selectedCountry != null) ...[
                                Text(
                                  "${selectedCountry!.flagEmoji} +${selectedCountry!.phoneCode}",
                                  style: const TextStyle(
                                    fontSize: 18,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ] else ...[
                                AnimatedScale(
                                  scale: selectedCountry == null ? 1.0 : 0.0,
                                  duration: const Duration(milliseconds: 200),
                                  child: const Icon(
                                    Icons.arrow_drop_down_circle,
                                    color: Colors.blueAccent,
                                    size: 24,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                // Animated Login Button
                ScaleTransition(
                  scale: _scaleAnimation,
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: CustomButton(
                      text: isLoading ? "Sending..." : "Login", // Reflect loading state
                      onPressed: isLoading
                          ? () {} // No-op when loading
                          : () {
                              sendPhoneNumber(); // Call async method synchronously
                            }, // Non-null VoidCallback
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                // Animated Divider and "or" Text
                FadeTransition(
                  opacity: _fadeAnimation,
                  child: Row(
                    children: [
                      const Expanded(
                        child: Divider(color: Colors.white24),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          "or",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                      const Expanded(
                        child: Divider(color: Colors.white24),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                // Animated Google Sign-In Button
                ScaleTransition(
                  scale: _scaleAnimation,
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: isLoading
                          ? () {} // No-op when loading
                          : () {
                              _signInWithGoogle(); // Call async method synchronously
                            }, // Non-null VoidCallback
                      icon: Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Image.asset(
                          "assets/google-logo.png",
                          height: 24,
                          width: 24,
                        ),
                      ),
                      label: Text(
                        isLoading ? "Signing In..." : "Continue with Google", // Reflect loading state
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.blueAccent,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.blueAccent,
                        side: const BorderSide(color: Colors.white24),
                        elevation: 3,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(25.0),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                // Added comment to maintain line count
                // Navigation to OtpScreen is handled by AuthRepository after OTP is sent
              ],
            ),
          ),
        ),
      ),
    );
  }
}