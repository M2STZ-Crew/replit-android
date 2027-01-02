# Releasing RepLiT on Google Play

Google Play's copy is the only one people get since v2.0.18 (2 January 2027). Any other
Android copy is the file of the old download page (up to v2.0.17), a trial build or a
laptop's:

| | Google Play's copy | Any other |
| --- | --- | --- |
| Signed with | the Play upload key, then Play's own key | the team's debug key |
| Updates | Google Play; "Check for updates" asks it | none: it says that it is outdated, with a button to Google Play |
| Developer options on | a warning with **Continue anyway** (Google's test phones have them on) | blocked (Exit, or call 911) |

It is built with
`flutter build appbundle --android-project-arg=playStore=true --dart-define=PLAY_STORE=true`
(see `.github/workflows/android-release.yml` and `android/app/build.gradle.kts`), which is
how a copy knows by itself what it is. It registers with the server as `"1.12.44 play"`, so
the server knows too, and tells only the others that they are outdated (backend v1.12.75).

## 1. The upload key (once)

Make it on a laptop with Android Studio's `keytool`, and keep the file and its
passwords in a password manager. Never put them in the repository.

```bash
"/c/Program Files/Android/Android Studio/jbr/bin/keytool.exe" -genkeypair -v -keystore upload.jks -alias upload -keyalg RSA -keysize 4096 -validity 10000
```

```bash
base64 -w0 upload.jks > upload.jks.b64
```

In GitHub: **Settings → Secrets and variables → Actions → New repository secret**:

- `UPLOAD_KEYSTORE_BASE64`: the contents of `upload.jks.b64`
- `UPLOAD_KEYSTORE_PASSWORD`: the keystore password
- `UPLOAD_KEY_ALIAS`: `upload`
- `UPLOAD_KEY_PASSWORD`: the key password

Then delete `upload.jks.b64`. Without these secrets a release stops at its first
step.

## 2. Getting the bundle

Push to `main` (or **Actions → Android release → Run workflow**). The run
keeps the artifact **RepLiT-play-<run number>**, which holds
`app-release.aab`. Since 15 Dec 2026 **Google Play upload**
(`play-upload.yml`) sends it to Play by itself (section 5); download it only
to upload by hand.

## 3. Play Console (once)

- **Create the app**: name, default language, App, Free.
- **App signing**: keep Play App Signing (the default) and upload the `.aab`.
- **Privacy policy**: `https://reportwhatslit-app.vercel.app/privacy` (the
  citizens' site, not the console).
- **Account deletion**: in the app, Profile → Delete my account; on the web,
  `https://reportwhatslit-app.vercel.app/delete-account`. The account is
  frozen for 30 days (restorable), then deleted; say so in the Data safety
  form's deletion answers.
- **App access**: give the reviewers the practice accounts (backend v1.12.54):
  a citizen, a Coordinator and a Responder of the "RepLiT Practice"
  organization. Practice accounts see only practice fires, and real accounts
  never see theirs, so a reviewer's report reaches no real responder. Since
  v1.12.67 Coordinators and Responders sign in on the Play copy too;
  administrators use the web console only. Type the passwords into Play
  Console yourself; they are never in this repository. Leave Google's
  automated device testing off.
- **Ads**: none. **Target audience**: 18 and over. **Content rating**: answer
  the questionnaire (emergency reporting, no user-to-user chat).
- **Data safety**: location (precise, optional; in the background too, since
  v1.12.67, for fire alerts near the citizen and a dispatched responder's
  tracking), name,
  email, phone number, date of birth and gender (optional), photos (reports, and
  National ID photos deleted after review), app interactions (answers to
  alerts), device identifiers (the notification token). Shared with service
  providers only; encrypted in transit; people can ask for deletion.
- **Sensitive permissions** (both back since v1.12.67):
  - *Background location*: "Do you see it too?" alerts the people within
    100 m of a new fire, which needs to know where citizens are with the
    app closed. The declaration needs a short video: RepLiT's own notice on
    the map, Android's "Allow all the time", and an alert reaching a closed
    app.
  - *Foreground service (location)*: a dispatched responder's position goes
    to command every five seconds until fire out, with the ongoing "Sharing
    your location with command" notification (v1.12.69). The declaration
    needs a video of "I am going" starting it, and what happens if it is
    stopped: command loses the unit on the map.
- **Government features**: RepLiT is a community reporting app for Barangay 76
  Zone 10. If the listing names BFP or PNP, be ready to show their
  authorization, or describe them as partner responders without their logos.

### New personal developer accounts

A personal account made after 13 November 2023 must run a **closed test with
at least 12 testers, opted in for 14 days in a row**, before it can apply for
production. Start it as soon as the first bundle is uploaded. An organization
account (with a D-U-N-S number) does not need this.

## 4. Each release

1. Raise `version:` in `pubspec.yaml`, merge to `main`.
2. **Android release** builds the bundle; when it succeeds,
   **Google Play upload** puts the bundle on **open testing** with the
   release's "What's new" and sends it for Google's review. Managed
   publishing is off, so it goes live there once Google approves (hours to
   days).
3. To give it to everyone: **Actions → Google Play to production → Run
   workflow** (empty version code: the newest on open testing). Google
   reviews that too.
4. Play tells Play users of the update, and the Play copy's "Update" opens
   Play's own update screen; the server sends them no push.

## 5. Automatic upload (once)

The upload signs in with **Workload Identity Federation**: GitHub gives the
run a short-lived token naming this repository and branch, and Google Cloud
exchanges it for the release service account's, only for `main` of
`M2STZ-Crew/replit-android` (repository id 1356186829, which survives a
rename). There is no key file to leak.

In the RepLiT Google Cloud project:

1. Enable **Google Play Android Developer API**, **IAM Service Account
   Credentials API** and **Security Token Service API**.
2. Service account `play-release`, with no roles in the project.
3. Workload identity pool `github`, provider `replit-android` (OpenID
   Connect), issuer `https://token.actions.githubusercontent.com`:
   - attribute mapping: `google.subject` = `assertion.sub`,
     `attribute.repository_id` = `assertion.repository_id`,
     `attribute.ref` = `assertion.ref`
   - attribute condition:
     `assertion.repository_id == '1356186829' && assertion.ref == 'refs/heads/main'`
4. On the service account, grant **Workload Identity User** to
   `principalSet://iam.googleapis.com/projects/<project number>/locations/global/workloadIdentityPools/github/attribute.repository_id/1356186829`.

In Play Console, **Users and permissions → Invite new users**: the service
account's email, app **RepLiT**, with *Release apps to testing tracks* and
*Release to production, exclude devices, and use Play App Signing*. In
**Publishing overview**, turn **Managed publishing** off.

In GitHub, **Settings → Secrets and variables → Actions → Variables** (not
secrets: neither is secret):

- `PLAY_WIF_PROVIDER`:
  `projects/<project number>/locations/global/workloadIdentityPools/github/providers/replit-android`
- `PLAY_SERVICE_ACCOUNT`: the service account's email

Until both are set, **Google Play upload** ends with a notice and the bundle
stays the release run's artifact. To send a release that was skipped:
**Actions → Google Play upload → Run workflow**, with that **Android
release** run's id (the number in its address).

If Play refuses a release (a declaration still missing, a policy question),
the run fails with Play's own message; the GitHub release is already out by
then.

## People who still have the old file

Google Play's copy is signed with a different key, so Android will not install it
over the file. RepLiT says so on the file's home screen since v2.0.18, and its
**Check for updates** since v1.12.67: uninstall, install from Google Play, and sign
in again. Reports and accounts are on the server and are not lost. Only a report that
the phone saved and could not send yet goes with the file, so the message waits until
it is sent.
