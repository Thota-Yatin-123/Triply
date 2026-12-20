import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class GroupService {
  GroupService() : _client = Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> getGroups() async {
    final result = await _client
        .from('groups')
        .select('id,name,description,owner_id,created_at')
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

  Future<void> transferOwnership(String groupId, String newOwnerId) async {
    await _client.rpc(
      'transfer_group_ownership',
      params: {'p_group_id': groupId, 'p_new_owner_id': newOwnerId},
    );
  }
}
