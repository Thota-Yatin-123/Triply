import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class GroupService {
  GroupService() : _client = Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> getGroups() async {
    final result = await _client
        .from('groups')
        .select('id,name,description,owner_id,created_at,image_path')
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(result);
  }

  Future<String> createGroup(String name, String description) async {
    final result = await _client.rpc(
      'create_group',
      params: {
        'p_name': name.trim(),
        'p_description': description.trim().isEmpty ? null : description.trim(),
      },
    );
    return result.toString();
  }

  Future<List<Map<String, dynamic>>> getMembers(String groupId) async {
    final result = await _client.rpc(
      'list_group_members',
      params: {'p_group_id': groupId},
    );
    return List<Map<String, dynamic>>.from(result);
  }

  Future<List<Map<String, dynamic>>> getInvitations(String groupId) async {
    final result = await _client.rpc(
      'list_group_invitations',
      params: {'p_group_id': groupId},
    );
    return List<Map<String, dynamic>>.from(result);
  }

  Future<List<Map<String, dynamic>>> searchTriplyAccounts(
    String groupId,
    String query,
  ) async {
    final result = await _client.rpc(
      'search_triply_accounts',
      params: {'p_group_id': groupId, 'p_query': query.trim()},
    );
    return List<Map<String, dynamic>>.from(result);
  }

  Future<void> inviteTriplyAccount(String groupId, String userId) async {
    await _client.rpc(
      'invite_triply_account',
      params: {'p_group_id': groupId, 'p_user_id': userId},
    );
  }

  Future<List<Map<String, dynamic>>> getMyInvitations() async {
    final result = await _client.rpc('list_my_group_invitations');
    return List<Map<String, dynamic>>.from(result);
  }

  Future<void> acceptTriplyInvitation(String invitationId) async {
    await _client.rpc(
      'accept_triply_group_invitation',
      params: {'p_invitation_id': invitationId},
    );
  }

  Future<void> declineTriplyInvitation(String invitationId) async {
    await _client.rpc(
      'decline_triply_group_invitation',
      params: {'p_invitation_id': invitationId},
    );
  }

  Future<void> setGroupImagePath(String groupId, String? path) async {
    await _client.rpc(
      'set_group_image_path',
      params: {'p_group_id': groupId, 'p_image_path': path},
    );
  }

  Future<String> uploadGroupPhoto(
    String groupId,
    List<int> bytes,
    String extension,
    String contentType,
  ) async {
    final path = '$groupId/group.$extension';
    await _client.storage
        .from('group-photos')
        .uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: FileOptions(upsert: true, contentType: contentType),
        );
    try {
      await setGroupImagePath(groupId, path);
    } catch (_) {
      await _client.storage.from('group-photos').remove([path]);
      rethrow;
    }
    return path;
  }

  Future<void> removeGroupPhoto(String groupId, String? oldPath) async {
    await setGroupImagePath(groupId, null);
    if (oldPath != null && oldPath.isNotEmpty) {
      await _client.storage.from('group-photos').remove([oldPath]);
    }
  }

  Future<String> getGroupPhotoUrl(String path) {
    return _client.storage.from('group-photos').createSignedUrl(path, 3600);
  }

  String _generateToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  Future<String> inviteMember(String groupId, String email) async {
    final token = _generateToken();
    final tokenHash = sha256.convert(utf8.encode(token)).toString();

    await _client.rpc(
      'invite_group_member',
      params: {
        'p_group_id': groupId,
        'p_email': email.trim().toLowerCase(),
        'p_token_hash': tokenHash,
        'p_expires_at': DateTime.now()
            .toUtc()
            .add(const Duration(days: 7))
            .toIso8601String(),
      },
    );

    return token;
  }

  Future<String> acceptInvitation(String token) async {
    final tokenHash = sha256.convert(utf8.encode(token.trim())).toString();
    final result = await _client.rpc(
      'accept_group_invitation',
      params: {'p_token_hash': tokenHash},
    );
    return result.toString();
  }

  Future<void> revokeInvitation(String invitationId) async {
    await _client.rpc(
      'revoke_group_invitation',
      params: {'p_invitation_id': invitationId},
    );
  }

  Future<void> removeMember(String groupId, String userId) async {
    await _client.rpc(
      'remove_group_member',
      params: {'p_group_id': groupId, 'p_user_id': userId},
    );
  }

  Future<void> setAdmin(String groupId, String userId, bool makeAdmin) async {
    await _client.rpc(
      'set_group_admin',
      params: {
        'p_group_id': groupId,
        'p_user_id': userId,
        'p_make_admin': makeAdmin,
      },
    );
  }

  Future<void> updateGroup(
    String groupId,
    String name,
    String description,
  ) async {
    await _client.rpc(
      'update_group_details',
      params: {
        'p_group_id': groupId,
        'p_name': name.trim(),
        'p_description': description.trim().isEmpty ? null : description.trim(),
      },
    );
  }

  Future<void> deleteGroup(String groupId) async {
    await _client.rpc('delete_group', params: {'p_group_id': groupId});
  }

  Future<void> leaveGroup(String groupId) async {
    final userId = _client.auth.currentUser!.id;
    await removeMember(groupId, userId);
  }

  Future<Map<String, dynamic>> getMyPrivateProfile() async {
    final result = await _client.rpc('get_my_private_profile');
    return Map<String, dynamic>.from(result as Map);
  }

  Future<void> saveMyPrivateProfile({
    required String? dateOfBirth,
    required String? bloodGroup,
    required List<String> allergies,
    required String? medicalNotes,
    required List<Map<String, dynamic>> emergencyContacts,
    required List<Map<String, dynamic>> identityDocuments,
  }) async {
    await _client.rpc(
      'save_my_private_profile',
      params: {
        'p_date_of_birth': dateOfBirth,
        'p_blood_group': bloodGroup,
        'p_allergies': allergies,
        'p_medical_notes': medicalNotes,
        'p_emergency_contacts': emergencyContacts,
        'p_identity_documents': identityDocuments,
      },
    );
  }

  Future<void> setProfileSharing(
    String groupId,
    String field,
    bool shared,
  ) async {
    await _client.rpc(
      'set_my_group_profile_sharing',
      params: {'p_group_id': groupId, 'p_field_key': field, 'p_shared': shared},
    );
  }

  Future<List<Map<String, dynamic>>> getGroupMemberProfiles(
    String groupId,
  ) async {
    final result = await _client.rpc(
      'get_group_member_profiles',
      params: {'p_group_id': groupId},
    );
    return List<Map<String, dynamic>>.from(result);
  }

  Future<Set<String>> getMyGroupProfileSharing(String groupId) async {
    final result = await _client.rpc(
      'get_my_group_profile_sharing',
      params: {'p_group_id': groupId},
    );
    return List<Map<String, dynamic>>.from(result)
        .map((row) => row['field_key'].toString())
        .toSet();
  }

  Future<List<Map<String, dynamic>>> getMyTrips() async {
    final result = await _client
        .from('trips')
        .select(
          'id,origin,destination,departure,transport,from_code,to_code,carrier,service_number',
        )
        .order('departure', ascending: true);

    return List<Map<String, dynamic>>.from(result);
  }

  Future<List<Map<String, dynamic>>> getMyGroupTripSharingTrips({
    required String groupId,
    String query = '',
    String status = 'all',
    int limit = 25,
    int offset = 0,
  }) async {
    final result = await _client.rpc(
      'list_my_group_trip_sharing',
      params: {
        'p_group_id': groupId,
        'p_query': query,
        'p_status': status,
        'p_limit': limit,
        'p_offset': offset,
      },
    );

    return List<Map<String, dynamic>>.from(result);
  }

  Future<List<Map<String, dynamic>>> getGroupSharedTrips(String groupId) async {
    final result = await _client.rpc(
      'list_group_shared_trips',
      params: {'p_group_id': groupId},
    );
    return List<Map<String, dynamic>>.from(result);
  }

  Future<bool> getGroupTripAutoSharing(String groupId) async {
    final result = await _client.rpc(
      'get_group_trip_auto_sharing',
      params: {'p_group_id': groupId},
    );
    return result == true;
  }

  Future<void> setGroupTripAutoSharing(String groupId, bool enabled) async {
    await _client.rpc(
      'set_group_trip_auto_sharing',
      params: {'p_group_id': groupId, 'p_enabled': enabled},
    );
  }

  Future<void> setTripSharing(
    String groupId,
    String tripId,
    bool shared,
  ) async {
    await _client.rpc(
      'set_group_trip_sharing',
      params: {'p_group_id': groupId, 'p_trip_id': tripId, 'p_shared': shared},
    );
  }

  Future<void> transferOwnership(String groupId, String newOwnerId) async {
    await _client.rpc(
      'transfer_group_ownership',
      params: {'p_group_id': groupId, 'p_new_owner_id': newOwnerId},
    );
  }
}
