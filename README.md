# TinyTG-h TDLib builds

This repository compiles the AArch64 Linux TDLib library used by TinyTG-h. The build checks out the exact commit in [upstream.env](upstream.env) directly from [Telegram's official TDLib repository](https://github.com/tdlib/td). It checks that the checkout is clean before and after compiling and rejects binaries requiring glibc newer than 2.34.

The [public workflow](.github/workflows/build-tdlib.yml) uploads the library, its SHA-256, an ELF and build environment report, the upstream license and the signed build record. It runs on changes to the build recipe on `main` and can also be run manually from Actions. Verify a library extracted from an app release or downloaded from a completed workflow run.

## Signed build record

With an authenticated [GitHub CLI](https://cli.github.com/), run the command below in the folder containing the library. Use the actual library from the package you intend to run.

```sh
gh attestation verify libtdjson.so \
  --repo Noksjava/TinyTG-h-tdlib \
  --signer-workflow Noksjava/TinyTG-h-tdlib/.github/workflows/build-tdlib.yml \
  --source-ref refs/heads/main \
  --deny-self-hosted-runners \
  --predicate-type 'https://github.com/Noksjava/TinyTG-h-tdlib/blob/main/README.md#signed-build-record' \
  --format json --jq '.[].verificationResult.statement.predicate'
```

The result should show `https://github.com/tdlib/td` as the source, the full upstream commit identified in the app release notes and `unmodified_checkout_verified: true`. The run URL links to the build log and recipe. Verification checks the bytes against the signed record from this workflow and relies on the public runner and build environment. It takes no compilation on the verifier's computer.
