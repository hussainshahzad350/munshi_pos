/// UI-only feature flags for Munshi POS (Windows desktop).
///
/// Single-User Owner Mode hides User Management from navigation while leaving
/// `008_authentication.sql`, `auth_users`, `user_management.dart`, and all
/// append-only `auth_approvals` / `audit_events` owner-ID stamping intact.
const bool kEnableMultiUserUi = false;
