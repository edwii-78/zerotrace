class UserModel {
  final String name;
  final String uid;
  final String profilePic;
  final bool isOnline;
  final String phoneNumber;
  final String about;
  final List<String> groupId; // Field is fine as is

  UserModel({
    required this.name,
    required this.uid,
    required this.profilePic,
    required this.isOnline,
    required this.phoneNumber,
    required this.about,
    required this.groupId, // Added as required parameter
  });

  Map<String, dynamic> toMap() => {
        'name': name,
        'uid': uid,
        'profilePic': profilePic,
        'isOnline': isOnline,
        'phoneNumber': phoneNumber,
        'about': about,
        'groupId': groupId, // Added to map
      };

  factory UserModel.fromMap(Map<String, dynamic> map) => UserModel(
        name: map['name'] ?? '',
        uid: map['uid'] ?? '',
        profilePic: map['profilePic'] ?? '',
        isOnline: map['isOnline'] ?? false,
        phoneNumber: map['phoneNumber'] ?? '',
        about: map['about'] ?? '',
        groupId: List<String>.from(map['groupId'] ?? []), // Added with default empty list
      );
}