# h3nc4 apt

The apt repository at `https://apt.h3nc4.com`. Other repositories build the packages and attach them to their GitHub Releases. This one turns those assets into a signed index on GitHub Pages.

## Using it

Dreamweaver's `dreamweaver-archive-keyring` and `dreamweaver-apt-source` packages set this up. By hand it is the key and one sources entry:

```sh
sudo wget -O /usr/share/keyrings/h3nc4-apt.asc https://apt.h3nc4.com/h3nc4-apt.asc
sudo tee /etc/apt/sources.list.d/h3nc4-apt.sources <<'EOF'
Types: deb
URIs: https://apt.h3nc4.com
Suites: dreamweaver
Components: main
Signed-By: /usr/share/keyrings/h3nc4-apt.asc
EOF
sudo apt update
```

The key is `13F99F470D1DED8047781E11FE06EC689335F63E`, and `keys/h3nc4-apt.asc` holds its public half.

## Suites

| suite | holds | for |
| --- | --- | --- |
| `dreamweaver` | the `dreamweaver-*` packages, the `dwm`, `st` and `dmenu` forks, and `bibverse` | Debian trixie and Devuan excalibur alike |
| `ceres` | `xlibre-opt` from xlibre-devuan | Devuan unstable |

The suite is named after the distribution, not after a release, because one build serves both bases: the `dreamweaver-*` packages are `Architecture: all`, and the forks link against libraries that trixie and excalibur share. A codename such as `trixie` reads as Debian alone. `ceres` is Devuan unstable, whose builds would upgrade a stable system past its own release. XLibre's Devuan builds stay in `ceres` for that reason.

Each suite has one index, `binary-amd64`. A release may also attach arm64 builds, and `apt-repo.sh` leaves them out of it.

## How it works

`repositories` lists one `<suite> <owner>/<repo>` per line, and `#` starts a comment. `scripts/fetch.sh` downloads the `.deb` assets of the last three releases of each, and keeps a file only when its `.asc` verifies against `keys/release-signers.asc`, the Dreamweaver release key `3BC15CA502A834A6927527DA6B8614EABCBC4AA4`. `scripts/apt-repo.sh` then writes `dists/<suite>/` and `pool/<suite>/` beside the public key and the `CNAME`. The key from `APT_SIGNING_KEY` signs `InRelease` and `Release.gpg`.

The workflow runs on a push to `main`, a `package-released` dispatch, a daily schedule and by hand. Every run first installs the packages from an index signed by a throwaway key, on a clean Debian and a clean Devuan. A pull request stops there, and the other events go on to publish. Each deploy replaces the whole site, so the index always matches the releases.

## Adding a repository

The repository attaches its `.deb` to a release together with a detached `.deb.asc` signature made by the release key. A line in `repositories` names it. To get the package indexed without waiting for the schedule, its release workflow ends with a dispatch:

```yaml
      - name: Tell h3nc4/apt about the release
        env:
          GH_TOKEN: ${{ secrets.APT_DISPATCH_TOKEN }}
        run: gh api repos/h3nc4/apt/dispatches -f event_type=package-released
```

`APT_DISPATCH_TOKEN` is a fine-grained token limited to `h3nc4/apt` with Contents set to read and write, the permission GitHub requires for a dispatch.

## Configuration

Secrets: `APT_SIGNING_KEY`, the armored private key of `13F99F470D1DED8047781E11FE06EC689335F63E`, and `APT_SIGNING_PASSPHRASE`, empty or absent when the key has none.

Pages builds from GitHub Actions on the custom domain `apt.h3nc4.com`, with HTTPS enforced. DNS: a `CNAME` record from `apt.h3nc4.com` to `h3nc4.github.io`.

## Testing

`scripts/test.sh` needs Docker, `gh`, `gpg` and `apt-ftparchive`. It builds the index from what `repositories` lists and signs it with a key it generates. nginx serves the result, and both bases install the packages named on the command line from it. `-d <dir>` adds the `.deb` files of a local build to the `dreamweaver` suite:

```sh
./scripts/test.sh dwm-h3nc4 st-h3nc4 dmenu-h3nc4
./scripts/test.sh -d ../Dreamweaver/dist dwm-h3nc4 dreamweaver-core
```
