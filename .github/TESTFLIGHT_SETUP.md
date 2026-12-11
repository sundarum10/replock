# TestFlight setup (one time)

The `testflight` job in `ci.yml` archives RepLock on a GitHub macOS runner, signs it with automatic signing through an App Store Connect API key, and uploads it to TestFlight. Nothing here needs a Mac.

## 1. Apple Developer portal

1. Note your **Team ID** (Membership details page, 10 characters).
2. Bundle ids used: `com.sundar.replock` (app) and `com.sundar.replock.widgets` (Live Activity extension), App Group `group.com.sundar.replock`. If `com.sundar.replock` is already taken, change `RL_BUNDLE_PREFIX` and `RL_APP_GROUP` in `RepLock/project.yml` and `RepLockConstants.appGroupID` in `RepLock/Core/Sources/RepLockCore/Domain/Constants.swift` together.
3. Automatic signing with `-allowProvisioningUpdates` registers the App IDs, the App Group capability and provisioning profiles on the first archive. If it fails on the App Group, create the group by hand under Identifiers > App Groups and enable it on both App IDs.

## 2. App Store Connect

1. Apps > + > New App: platform iOS, name RepLock, bundle id `com.sundar.replock`, SKU `replock`.
2. Users and Access > Integrations > App Store Connect API > Team Keys > +. Role **Admin** (needed for cloud-managed signing certificates). Download the `.p8` file once and note the **Key ID** and the **Issuer ID**.

## 3. GitHub repository secrets

Settings > Secrets and variables > Actions > New repository secret:

| Secret | Value |
| --- | --- |
| `APPLE_TEAM_ID` | Team ID from step 1 |
| `APP_STORE_CONNECT_KEY_ID` | Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID |
| `APP_STORE_CONNECT_API_KEY_P8` | The whole text of the `.p8` file, including the BEGIN/END lines |

## 4. Run it

Push to `main`, or run the CI workflow by hand (Actions > CI > Run workflow). After the upload finishes, App Store Connect processes the build for 5 to 15 minutes, then it appears in the TestFlight app on the iPhone (add yourself as an internal tester once under TestFlight > Internal Testing).
