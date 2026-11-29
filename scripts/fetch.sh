#!/bin/sh
# Copyright (C) 2026  Henrique Almeida <me@h3nc4.com>
# This file is part of h3nc4 apt, under the GNU General Public License version 3 or later.

# Usage: fetch.sh <incoming>. Puts the .deb assets of each listed repository's last releases in
# <incoming>/<suite>/, keeping only those a key in keys/release-signers.asc signed.
set -eu

incoming="${1:?usage: fetch.sh <incoming>}"
cd "$(dirname "$0")/../"
keep="${APT_KEEP_RELEASES:-3}"

rm -rf "${incoming}"
mkdir -p "${incoming}"
incoming="$(CDPATH="" cd -- "${incoming}" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT
gpg --dearmor <keys/release-signers.asc >"${tmp}/signers.gpg"

grep -v '^#' repositories | while read -r suite repo; do
	[ -n "${repo}" ] || continue
	mkdir -p "${incoming}/${suite}"
	gh api "repos/${repo}/releases?per_page=${keep}" \
		--jq '.[] | select(.draft | not) | .tag_name' >"${tmp}/tags"
	while read -r tag; do
		dl="${tmp}/dl"
		rm -rf "${dl}"
		mkdir -p "${dl}"
		gh release download "${tag}" --repo "${repo}" --dir "${dl}" \
			--pattern '*.deb' --pattern '*.deb.asc' || continue
		for deb in "${dl}"/*.deb; do
			[ -f "${deb}" ] || continue
			if gpgv --quiet --keyring "${tmp}/signers.gpg" "${deb}.asc" "${deb}" 2>/dev/null; then
				mv "${deb}" "${incoming}/${suite}/"
				echo "${suite}: ${repo} ${tag} $(basename "${deb}")"
			else
				echo "$0: skipping ${repo} ${tag} $(basename "${deb}"), not signed by a release signer" >&2
			fi
		done
	done <"${tmp}/tags"
done
