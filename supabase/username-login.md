# Username sign-in setup

1. Run the latest `supabase/setup.sql` in the SQL Editor for the project used by the app.
2. Link the Supabase CLI to that project, then deploy the Edge Function from the repository root:

   ```powershell
   supabase functions deploy username-login
   ```

The function uses Supabase's server-side environment variables and does not expose
the service-role key to the app. Never add that key to the frontend configuration.

Existing accounts keep their passwords. Their initial username is derived from
the part of their email before `@` when it is valid and unique; otherwise the
migration assigns a generated username. Existing users can also continue signing
in with their registered email address.

To let new users sign in immediately without confirming email, open the project
in the Supabase Dashboard, go to **Authentication → Sign In / Providers → Email**,
turn off **Confirm email**, and save. New registrations will then receive a
session and the app will sign them in automatically.

Users created before this setting was changed may still need confirmation. If
one cannot sign in, confirm that user from **Authentication → Users** in the
Dashboard. If sign-in reports that the username service is not configured,
confirm the SQL setup and Edge Function deployment above, then inspect the
function logs in the Dashboard.
