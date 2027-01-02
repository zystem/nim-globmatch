# Releasing and verifying a release

How a release is made, and how to check that a tag is the maintainer's. This is a how-to page.

## Make a release (maintainer)

1. Update the version in `globmatch.nimble` and move the entries of `CHANGELOG.md` under the new version and date; merge that in a pull request.
2. From an up-to-date `main`, make a **signed annotated tag** with the SSH key of the maintainer:

   ```sh
   git config gpg.format ssh
   git config user.signingkey ~/.ssh/zystem.pub   # the public key; the private key is in ssh-agent
   git tag -s v0.2.1 -m "globmatch 0.2.1"
   git push origin v0.2.1
   ```

3. Nothing more to do: the push of the tag starts [release.yml](../.github/workflows/release.yml). It runs the tests, then the shared workflow `release-library.yml` of [zystem/ci](https://github.com/zystem/ci) (pinned by hash) checks that the tag is annotated, signed with a key of `docs/allowed_signers` and on `main`, and makes the GitHub release with the notes of the changelog section of that version and no files. It fails when the tag is not signed. The workflow has not made a release of this project yet: not run.

The release is a tag of source: the project builds no binary, so there is nothing else to sign. No release key is stored in the repository or in the settings of GitHub.

## Verify a tag (anyone)

The public keys of the two maintainers are in [allowed_signers](allowed_signers) (the second one has the name `*`, so any tagger name is accepted; the key decides). With the repository cloned:

```sh
git config gpg.ssh.allowedSignersFile docs/allowed_signers
git tag -v v0.2.1
```

A good tag prints a line such as `Good "git" signature for zystem with ED25519 key SHA256:...`; a tag that is not signed, or is signed by another key, prints an error and exits with a non-zero code. The fingerprint to expect: `ssh-keygen -lf docs/allowed_signers` (the file has the form of a key file with a name in front; copy the key to a file of its own to read it).

## What was and was not run

The tag `v0.1.0` (2026-12-17) was made before this page and is annotated but **not signed**; tags from the next release on are signed. Not run yet: a signed release and its verification by a person other than the maintainer.
