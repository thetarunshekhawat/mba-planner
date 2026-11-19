// Columns of `profiles` that signed-in clients may select. `friend_code` is
// deliberately absent: it is owner-only, read through the get_my_friend_code()
// RPC (migration 027), and `select('*')` on profiles fails for signed-in clients.
export const PROFILE_COLUMNS =
  'id, email, name, specializations, avatar_url, tour_seen_version, took_applied_ai';
