#!/bin/sh
# Copyright (C) 2026  Henrique Almeida <me@h3nc4.com>
# This file is part of h3nc4 apt, under the GNU General Public License version 3 or later.

# Usage: apt-repo.sh <incoming> <site>. One signed suite per <incoming>/<suite>/, signed by the
# secret key in GNUPGHOME that matches APT_PUBLIC_KEY, which defaults to keys/h3nc4-apt.asc.
set -eu

incoming="${1:?usage: apt-repo.sh <incoming> <site>}"
site="${2:?usage: apt-repo.sh <incoming> <site>}"
repo="$(CDPATH="" cd -- "$(dirname -- "$0")/.." && pwd)"
pub="${APT_PUBLIC_KEY:-${repo}/keys/h3nc4-apt.asc}"
component="main"
arch="amd64"

fpr="$(gpg --with-colons --show-keys "${pub}" | awk -F: '$1 == "fpr" { print $10; exit }')"
gpg --batch --list-secret-keys "${fpr}" >/dev/null || {
	echo "$0: no secret key for ${fpr} in GNUPGHOME" >&2
	exit 1
}
sign() {
	if [ -n "${APT_SIGNING_PASSPHRASE:-}" ]; then
		printf '%s\n' "${APT_SIGNING_PASSPHRASE}" |
			gpg --batch --yes --pinentry-mode loopback --passphrase-fd 0 --local-user "${fpr}" "$@"
	else
		gpg --batch --yes --local-user "${fpr}" "$@"
	fi
}

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
gpg --dearmor <"${pub}" >"${tmp}/pub.gpg"

rm -rf "${site}"
mkdir -p "${site}"
cp "${pub}" "${site}/h3nc4-apt.asc"
echo apt.h3nc4.com >"${site}/CNAME"
site="$(CDPATH="" cd -- "${site}" && pwd)"

for dir in "${incoming}"/*/; do
	suite="$(basename "${dir}")"
	set -- "${dir}"*.deb
	[ -f "$1" ] || {
		echo "$0: ${suite} has no packages, leaving it out" >&2
		continue
	}
	binary="dists/${suite}/${component}/binary-${arch}"
	mkdir -p "${site}/pool/${suite}" "${site}/${binary}"
	cp "$@" "${site}/pool/${suite}/"

	(
		cd "${site}"
		# A release may also attach arm64 builds, and this index is for one architecture only.
		apt-ftparchive --arch "${arch}" packages "pool/${suite}" >"${binary}/Packages"
		gzip -9nk "${binary}/Packages"
		# Written beside dists/ first, since apt-ftparchive would otherwise hash its own half-written output.
		apt-ftparchive \
			-o APT::FTPArchive::Release::Origin=h3nc4 \
			-o APT::FTPArchive::Release::Label=h3nc4 \
			-o APT::FTPArchive::Release::Suite="${suite}" \
			-o APT::FTPArchive::Release::Codename="${suite}" \
			-o APT::FTPArchive::Release::Architectures="${arch}" \
			-o APT::FTPArchive::Release::Components="${component}" \
			release "dists/${suite}" >Release.new
		mv Release.new "dists/${suite}/Release"
		sign --clearsign --output "dists/${suite}/InRelease" "dists/${suite}/Release"
		sign --armor --detach-sign --output "dists/${suite}/Release.gpg" "dists/${suite}/Release"
		gpgv --quiet --keyring "${tmp}/pub.gpg" "dists/${suite}/InRelease"
	)
	echo "${suite}: $# packages"
done

[ -d "${site}/dists" ] || {
	echo "$0: no suite had packages" >&2
	exit 1
}
