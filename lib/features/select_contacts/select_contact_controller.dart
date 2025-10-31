import 'package:flutter/material.dart';
import 'package:flutter_contacts/contact.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerotrace/features/select_contacts/select_contact_repository.dart'; // ✅ Fixed Import

// ✅ Use the correct provider
final getContactsProvider = FutureProvider<List<Contact>>((ref) async {
  final selectContactRepository = ref.watch(selectContactRepositoryProvider);
  return await selectContactRepository.getContacts();
});

final selectContactControllerProvider = Provider((ref) {
  final selectContactRepository = ref.watch(selectContactRepositoryProvider);
  return SelectContactController(
    ref: ref,
    selectContactRepository: selectContactRepository,
  );
});

class SelectContactController {
  final ProviderRef ref;
  final SelectContactRepository selectContactRepository;

  SelectContactController({
    required this.ref,
    required this.selectContactRepository,
  });

  void selectContact(Contact selectedContact, BuildContext context) {
    if (selectedContact.phones.isEmpty || selectedContact.phones.first.number.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Selected contact has no valid phone number.")),
      );
      return;
    }

    // ✅ Format the phone number correctly
    String formattedPhoneNumber = _formatPhoneNumber(selectedContact.phones.first.number);

    // Pass the contact and formatted phone number to repository
    selectContactRepository.selectContact(selectedContact, formattedPhoneNumber, context);
  }

  // ✅ Ensures phone numbers are cleaned but DOES NOT ADD "+91"
  String _formatPhoneNumber(String phoneNumber) {
    return phoneNumber
        .replaceAll(" ", "")   // Remove spaces
        .replaceAll("-", "")   // Remove dashes
        .replaceAll("(", "")   // Remove parentheses
        .replaceAll(")", "")   // Remove parentheses
        .trim();               // Trim any trailing spaces
  }
}
