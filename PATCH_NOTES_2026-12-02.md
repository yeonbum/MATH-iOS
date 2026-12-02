# MATE iOS crop and unsigned IPA patch

## Changes
- `iosApp/MATE/Views/MateRootView.swift`: Cropped image is queued until the crop sheet's `onDismiss`, avoiding attempted simultaneous sheet presentation. Cancellation clears the queue.
- `scripts/build_ios.sh`: `MATE_SKIP_SIMULATOR_BUILD=1` prepares dependencies and Xcode project without compiling a simulator app.
- `.github/workflows/ios-device-unsigned.yml`: Sets `MATE_SKIP_SIMULATOR_BUILD=1` for device IPA workflow and prints the relevant errors on failure. Actual IPA packaging remains based on Release-iphoneos.

## Verification
- Original uploaded `logs/prepare.log` and `logs/iphone-build.log` both contain `BUILD SUCCEEDED` (November 23). These logs do not explain a later GitHub HTTP `Internal server error` / correlation ID.
- Local Bash syntax (`bash -n`) and workflow YAML parsing passed.
- Full Xcode Swift compilation cannot be rerun in this Linux environment; verify with GitHub Actions on macOS.
- This archive deliberately omits `.git`, prior `ipa/` and `logs/` outputs; an earlier unsigned IPA is NOT a build of this patch.

## Usage
Copy the project files into the existing Git repository, commit and push, then run `MATE iPhone Unsigned IPA` via GitHub Actions -> Run workflow. If GitHub web UI displays `Internal server error` before starting a job, retry from Actions or consult GitHub status/support with the correlation ID; this is not itself a compiler diagnostic.
