import 'package:flutter/material.dart';
import 'package:flutter_contacts/contact.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerotrace/common/widgets/error.dart';
import 'package:zerotrace/common/widgets/loader.dart';
import 'package:zerotrace/features/select_contacts/select_contact_controller.dart';

class SelectContactsScreen extends ConsumerStatefulWidget {
  static const String routeName = '/select-contact';

  const SelectContactsScreen({super.key});

  @override
  _SelectContactsScreenState createState() => _SelectContactsScreenState();
}

class _SelectContactsScreenState extends ConsumerState<SelectContactsScreen> {
  final TextEditingController searchController = TextEditingController();
  List<Contact> filteredContacts = [];

  void selectContact(Contact selectedContact, BuildContext context) {
    if (selectedContact.phones.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Selected contact has no phone number."),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    ref.read(selectContactControllerProvider).selectContact(selectedContact, context);
  }

  // Enhanced filtering for more efficient and accurate search
  void filterContacts(List<Contact> contacts) {
    final query = searchController.text.toLowerCase().trim();
    if (query.isEmpty) {
      setState(() {
        filteredContacts = List.of(contacts); // Create a copy of the contacts list
      });
      return;
    }

    setState(() {
      filteredContacts = contacts.where((contact) {
        final name = contact.displayName.toLowerCase();
        final phone = contact.phones.isNotEmpty ? contact.phones.first.number.toLowerCase() : '';
        return name.contains(query) || phone.contains(query);
      }).toList();

      // Sort for better accuracy: exact matches first, then partial matches
      filteredContacts.sort((a, b) {
        final aName = a.displayName.toLowerCase();
        final bName = b.displayName.toLowerCase();
        final aPhone = a.phones.isNotEmpty ? a.phones.first.number.toLowerCase() : '';
        final bPhone = b.phones.isNotEmpty ? b.phones.first.number.toLowerCase() : '';

        // Prioritize exact matches (query matches start of name or phone)
        final aExactMatch = aName.startsWith(query) || aPhone.startsWith(query) ? 0 : 1;
        final bExactMatch = bName.startsWith(query) || bPhone.startsWith(query) ? 0 : 1;
        if (aExactMatch != bExactMatch) return aExactMatch.compareTo(bExactMatch);

        // If no exact match, sort by relevance (shorter distance to query)
        final aDistance = _levenshteinDistance(aName, query) + _levenshteinDistance(aPhone, query);
        final bDistance = _levenshteinDistance(bName, query) + _levenshteinDistance(bPhone, query);
        return aDistance.compareTo(bDistance);
      });
    });
  }

  // Levenshtein distance for more accurate sorting
  int _levenshteinDistance(String s, String t) {
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;
    final matrix = List.generate(s.length + 1, (_) => List.filled(t.length + 1, 0));
    for (int i = 0; i <= s.length; i++) {
      matrix[i][0] = i;
    }
    for (int j = 0; j <= t.length; j++) {
      matrix[0][j] = j;
    }
    for (int i = 1; i <= s.length; i++) {
      for (int j = 1; j <= t.length; j++) {
        final cost = s[i - 1] == t[j - 1] ? 0 : 1;
        matrix[i][j] = [
          matrix[i - 1][j] + 1,
          matrix[i][j - 1] + 1,
          matrix[i - 1][j - 1] + cost
        ].reduce((a, b) => a < b ? a : b);
      }
    }
    return matrix[s.length][t.length];
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final contactsFuture = ref.watch(getContactsProvider);

    return Scaffold(
      backgroundColor: Colors.black, // Black background for modern look
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0, // No shadow for a flat, modern design
        title: const Text(
          'Select Contact',
          style: TextStyle(
            color: Colors.blueAccent, // Blue accent for title
            fontSize: 24,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5, // Slight modern touch
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.blueAccent),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: contactsFuture.when(
          data: (contactList) {
            if (contactList.isEmpty) {
              return const Center(
                child: Text(
                  "No contacts found. Please check permissions in settings.",
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              );
            }

            return Column(
              children: [
                // Modern search bar with animations
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: TextField(
                    controller: searchController,
                    onChanged: (value) => filterContacts(contactList),
                    decoration: InputDecoration(
                      hintText: 'Search contacts...',
                      hintStyle: const TextStyle(
                        color: Colors.grey,
                        fontSize: 16,
                      ),
                      prefixIcon: const Icon(Icons.search, color: Colors.blueAccent),
                      filled: true,
                      fillColor: Colors.grey[900], // Dark grey for contrast
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.blueAccent, width: 2),
                      ),
                    ),
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
                const SizedBox(height: 12),
                // Contact list with modern styling
                Expanded(
                  child: ListView.builder(
                    itemCount: (searchController.text.isEmpty ? contactList : filteredContacts).length,
                    itemBuilder: (context, index) {
                      final contact = searchController.text.isEmpty ? contactList[index] : filteredContacts[index];
                      final phoneNumber = contact.phones.isNotEmpty ? contact.phones.first.number : "No phone number";

                      return GestureDetector(
                        onTap: () => selectContact(contact, context),
                        child: Card(
                          elevation: 4, // Increased elevation for a floating effect
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16), // More pronounced curve
                          ),
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Colors.grey[850]!, // Darker grey
                                  Colors.grey[900]!, // Slightly lighter grey
                                ],
                              ),
                              borderRadius: BorderRadius.circular(16), // Match card curve
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.blueAccent.withOpacity(0.2), // Subtle blue glow
                                  blurRadius: 6,
                                  spreadRadius: 1,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                radius: 24,
                                backgroundColor: Colors.transparent, // No grey background
                                child: ClipOval(
                                  child: contact.photo == null
                                      ? const Icon(Icons.person, size: 48, color: Colors.grey)
                                      : Image.memory(
                                          contact.photo!,
                                          width: 48,
                                          height: 48,
                                          fit: BoxFit.cover,
                                          errorBuilder: (context, error, stackTrace) {
                                            return const Icon(Icons.person, size: 48, color: Colors.grey);
                                          },
                                        ),
                                ),
                              ),
                              title: Text(
                                contact.displayName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              subtitle: Text(
                                phoneNumber,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
          error: (err, trace) => ErrorScreen(
            error: err.toString(),
          ),
          loading: () => const Loader(),
        ),
      ),
    );
  }
}