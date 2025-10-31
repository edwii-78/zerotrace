import 'package:flutter/material.dart';
import 'package:pinput/pinput.dart';
import 'package:zerotrace/auth_screen/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerotrace/auth_screen/register_screen.dart';
import 'package:zerotrace/auth_screen/user_info.dart';
import 'package:zerotrace/auth_screen/widgets/custom_button.dart';
import 'package:flutter/scheduler.dart'; // Added for addPostFrameCallback

class OtpScreen extends ConsumerStatefulWidget {
  static const String routeName = "/otp-screen";
  final String verificationId;

  const OtpScreen({super.key, required this.verificationId});

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen>
    with SingleTickerProviderStateMixin {
  String? otpCode;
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

    _scaleAnimation = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutBack),
    );
  }

  @override
  void dispose() {
    _isAnimationControllerDisposed = true; // Mark controller as disposed
    _animationController.dispose();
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

  // Custom Slide Route Transition
  Route _createSlideRoute(Widget page) {
    return PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        const begin = Offset(1.0, 0.0); // Slide from right
        const end = Offset.zero;
        const curve = Curves.easeInOut;
        var tween = Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
        return SlideTransition(
          position: animation.drive(tween),
          child: child,
        );
      },
    );
  }

  Future<void> verifyOtp() async { // Async method for OTP verification
    if (otpCode != null && otpCode!.length == 6) {
      setState(() => isLoading = true);
      try {
        _safeReverseAnimation();
        await ref.read(authControllerProvider).verifyOTP(
              context,
              widget.verificationId,
              otpCode!,
            );
        if (mounted) {
          Navigator.pushReplacement(
            context,
            _createSlideRoute(const UserInfoScreen()),
          );
          SchedulerBinding.instance.addPostFrameCallback((_) {
            if (mounted) _safeForwardAnimation();
          });
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                e.toString().contains('network')
                    ? 'Network error: Please check your connection and try again.'
                    : 'Invalid OTP or verification failed: $e',
              ),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() => isLoading = false);
        }
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enter a valid 6-digit OTP'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 3),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false, // Prevents default resizing
      body: SafeArea(
        child: Stack(
          children: [
            // Animated Back Arrow Button with Slide Transition
            Positioned(
              top: 20,
              left: 20,
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.blueAccent),
                  onPressed: () {
                    _safeReverseAnimation();
                    Navigator.pushReplacement(
                      context,
                      _createSlideRoute(const RegisterScreen()),
                    );
                    SchedulerBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _safeForwardAnimation();
                    });
                  },
                ),
              ),
            ),
            // Main Content with ScrollView to Fix Overflow
            Center(
              child: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom, // Adjust for keyboard
                    left: 30,
                    right: 30,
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
                            "assets/image3.jpg",
                            height: 180,
                            fit: BoxFit.contain, // Maintain aspect ratio
                          ),
                        ),
                      ),
                      const SizedBox(height: 40),
                      // Animated Title Text
                      FadeTransition(
                        opacity: _fadeAnimation,
                        child: const Text(
                          "Enter the code",
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Animated Instruction Text
                      FadeTransition(
                        opacity: Tween<double>(begin: 0.0, end: 1.0).animate(
                          CurvedAnimation(
                            parent: _animationController,
                            curve: const Interval(0.2, 1.0, curve: Curves.easeIn),
                          ),
                        ),
                        child: const Text(
                          "We’ve sent a 6-digit code to your phone",
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.white70,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 30),
                      // Animated Pinput
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                        child: Pinput(
                          length: 6,
                          defaultPinTheme: PinTheme(
                            width: 56,
                            height: 56,
                            textStyle: const TextStyle(
                              fontSize: 20,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.blueAccent),
                              borderRadius: BorderRadius.circular(12),
                              color: Colors.black,
                            ),
                          ),
                          focusedPinTheme: PinTheme(
                            width: 56,
                            height: 56,
                            textStyle: const TextStyle(
                              fontSize: 20,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.blueAccent),
                              borderRadius: BorderRadius.circular(12),
                              color: Colors.blueAccent.withOpacity(0.2),
                            ),
                          ),
                          onCompleted: (value) => setState(() => otpCode = value),
                        ),
                      ),
                      const SizedBox(height: 40),
                      // Animated Verify Button with Slide Transition to UserInfoScreen
                      ScaleTransition(
                        scale: _scaleAnimation,
                        child: SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: CustomButton(
                            text: isLoading ? "Verifying..." : "Verify", // Reflect loading state
                            onPressed: isLoading
                                ? () {} // No-op when loading
                                : () {
                                    verifyOtp(); // Call async method synchronously
                                  }, // Non-null VoidCallback
                          ),
                        ),
                      ),
                      const SizedBox(height: 20), // Extra padding at bottom
                      // Added comment to maintain line count
                      // Navigation from RegisterScreen is handled by AuthRepository
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}