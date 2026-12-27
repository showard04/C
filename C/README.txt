C — daily photo prompt app

SwiftUI iOS app with Supabase Auth, Postgres, and private Supabase Storage. Users create accounts, capture one photo for the shared UTC daily prompt, and add a caption. Accepted friends can see each other's moments automatically. The Friends feed refreshes when opened and supports pull-to-refresh.

Connect a Supabase project

1. Create a Supabase project.
2. Run `../supabase/migrations/001_initial_schema.sql` in the project's SQL Editor. It creates the profile and prompt tables, friend-request and block rules, shared submissions, reports, the private photo bucket, and row-level security policies.
3. From the repository root, link the Supabase CLI to your project and deploy the `delete-account` Edge Function: `supabase link --project-ref YOUR_PROJECT_REF`, then `supabase functions deploy delete-account`. The function needs `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` in its server environment. Keep the service-role key in Supabase secrets only; never put it in the app.
4. Copy `../Config/Secrets.plist.example` to `Secrets.plist` in the `C` app folder. Set `SUPABASE_URL` and `SUPABASE_ANON_KEY` to the project's URL and publishable/anon client key. `Secrets.plist` is ignored by git and is bundled into the app as its runtime configuration.
5. In Supabase Auth, configure a production SMTP provider and email confirmation. Set the password-recovery email template to include the one-time code (`{{ .Token }}`), which the in-app password reset screen verifies.
6. Open `../C.xcodeproj` with Xcode 26 and run the C scheme on an iPhone.

Release readiness

The app icon is built from the in-app C mark and can be regenerated from the repository root with `swift scripts/generate_app_icon.swift`. A privacy policy draft is in `../docs/privacy-policy-template.md`; replace its bracketed fields and confirm it against the live services before publishing it at a public URL. Before distributing a build, replace the development bundle identifier `Personal.C` with an identifier owned by your Apple Developer account and select the signing team in Xcode. Add the policy URL to App Store Connect and complete App Privacy details based on the configured Supabase project. Verify account confirmation, password recovery, friend acceptance and automatic sharing, blocking, unfriending, and account deletion using two separate accounts on physical devices.

The SQL policies make each photo readable only by its owner and accepted friends. Blocking removes the friendship and hides both users' profiles, photos, and submissions from each other. Users can report moments and delete their account; account deletion removes their stored photos before deleting their profile and account. Do not disable row-level security.

The app target includes its camera usage description and supports iOS 17 and later. Existing locally saved `PhotoSubmission` JSON is migrated to the first account that signs in on that device and stays local in that account's Memories; those old photos are not automatically uploaded. Signing into another account does not expose them, and deleting the account removes its local archive and referenced photo files after cloud deletion succeeds.

`PrivacyInfo.xcprivacy` declares the app's account, profile, photo, caption, and UserDefaults use. Host a public privacy policy and make sure the App Store privacy answers match the actual Supabase deployment before release.
