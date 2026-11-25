import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/subscriptions/entitlement_provider.dart';
import 'package:taref_gps/features/workspaces/workspace_provider.dart';

void main() {
  test('workspace permissions require explicit boolean grants', () {
    expect(parseWorkspacePermissions(null), isEmpty);
    expect(parseWorkspacePermissions(['jobs.manage']), isEmpty);
    final permissions = parseWorkspacePermissions({
      'jobs.manage': true,
      'jobs.progress': false,
      'records.write': 'true',
      'jobs.review': 1,
      'jobs.submit': null,
    });
    expect(permissions['jobs.manage'], isTrue);
    expect(permissions['jobs.progress'], isFalse);
    expect(permissions['records.write'], isFalse);
    expect(permissions['jobs.review'], isFalse);
    expect(permissions['jobs.submit'], isFalse);
  });

  test('capability snapshot distinguishes current and legacy servers', () {
    final current = parseWorkspaceCapabilities({
      'workspace_permissions': {'members.manage': false},
    });
    expect(current.authoritative, isTrue);
    expect(current.allows('members.manage'), isFalse);

    final legacy = parseWorkspaceCapabilities({'features': []});
    expect(legacy.authoritative, isFalse);
  });

  test('server grants override company role assumptions', () {
    const workspace = WorkspaceState(
      companies: [CompanyWorkspace(id: 1, name: 'Team', role: 'owner')],
      activeCompanyId: 1,
    );
    const denied = WorkspaceCapabilities(
      permissions: {'members.manage': false, 'company.transfer': false},
      authoritative: true,
    );
    expect(canViewCompanyDirectory(workspace, null, denied), isFalse);
    expect(canTransferCompanyOwnership(workspace, null, denied), isFalse);

    const granted = WorkspaceCapabilities(
      permissions: {'members.manage': true},
      authoritative: true,
    );
    expect(canViewCompanyDirectory(workspace, null, granted), isTrue);
  });

  test('platform administrators require a company for record workflows', () {
    expect(canUsePersonalWorkspace('admin'), isFalse);
    expect(canUseRecordWorkspace('admin', null), isFalse);
    expect(canUseRecordWorkspace('admin', 12), isTrue);
    expect(canUsePersonalWorkspace('user'), isTrue);
    expect(canUseRecordWorkspace('user', null), isTrue);
  });
}
