# Android development signatures and existing installations

## Independently observed compatibility

The original 0.2 artifact was retrieved from
[Actions 49384814653](https://github.com/Khayom1/orom-game/actions/runs/49384814653),
artifact `16803994714`, for exact source
`fd678a1c1f01d9393826fb872437926eba20eaa3`. Its provider-bound ZIP SHA-256 is
`036b1fe52fee8e65062df1d58001cd29d87ce4b92b32bc5d4386dc7687890d67`.
Archive byte count and CRC were verified before reading the actual APK.

The APK SHA-256 is
`0910602d044b62bf5a693881f6bcecc5d1e2f46f5cb8f57dfc20b3b90e29b272`.
Independent local `com.android.apksig` 8.6.1 verification passed v2/v3 with zero
errors and warnings. The verifier JAR itself is pinned to
`c070ed1394629d74641aa0906f60b2ffa1ee77e6366a1f93437f59717b1aeb89`.
The actual packaged application is `com.orom.stillwaters`, versionCode2,
versionName0.2.0 and debuggable.

| Artifact | Public signing certificate SHA-256 |
| --- | --- |
| Original 0.2 / fd678a1 | `bc6763b04e3c13a4035d15b427f55ea3dbbb690cd22837fa792f3fc96c314562` |
| Independently accepted 0.5 / 15aa5d2 | `f7f91fe09624813a3974e320ddbd7a2f888a5b1363fe5097b1621bff351c8162` |

These certificates differ. The current development key cannot provide an
ordinary in-place update of that original 0.2 installation. Changing a version
number does not repair the signing relationship. No old private key or signing
lineage has been recovered, and no production key has been created.
See the primary [Android signing documentation](https://developer.android.com/studio/publish/app-signing).

This inspection is **upgrade compatibility evidence only**. The old APK's
successful signature and run do not validate any new 0.5 gameplay or export.

## Keep existing player data safe

Keep the existing application and its data until a usable backup has been
verified. Do not respond to a signature-mismatch installation error by blindly
uninstalling the application or clearing storage. Uninstallation can remove
private settings, saves and captured media.

If a trusted computer with Android Platform Tools is already available, the
observed debuggable 0.2 package permits a potential developer backup path.
With the device unlocked and USB debugging explicitly authorized, first stop
the game and inspect its private files:

```sh
adb shell am force-stop com.orom.stillwaters
adb shell run-as com.orom.stillwaters ls -la files
adb exec-out run-as com.orom.stillwaters tar -cf - files > OROM-private-files-backup.tar
tar -tf OROM-private-files-backup.tar
```

These are optional owner-run preservation steps, not a device migration that
this session performed. Check command exit status, inspect the archive, copy
it to another safe location and retain the original installation. Do not
automatically restore an arbitrary old private-data tree over the new app:
its file layout and save schema must be inspected and a restore verified on a
separate test installation first. The backup may contain private Gallery or
message data; it is not intended for a public issue or repository.

If no tested backup/restore route is available, retain the old installation
and test the new APK on a separate Android device or profile. The session has
not verified physical A35 backup, restore, signature migration or installation.
No device was reset and no user app was uninstalled.

## Prevent another silent development-key change

CI restores the existing development keystore from its established cache.
It now refuses a missing key instead of generating a different key silently.
Before export it hashes the public DER certificate; after export it validates
the actual `apksigner` certificate output against the accepted 0.5 identity.
The independent delivery verifier also requires this exact certificate.
Only the public fingerprint is in source control; the private keystore is
excluded from source and artifacts.

The cache is not a permanent production-key backup. If it expires or is lost,
the build intentionally stops until the existing identity can be restored
through an authorized secure process. Replacing the fingerprint in code does
not restore compatibility. Future release signing and secure long-term key
custody remain separate owner-controlled work; this is a development build.
