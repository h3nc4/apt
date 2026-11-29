#!/bin/sh
# Copyright (C) 2026  Henrique Almeida <me@h3nc4.com>
# This file is part of h3nc4 apt, under the GNU General Public License version 3 or later.

# Usage: test.sh [-d <dir of extra .deb>] <package>... Builds the index with a throwaway key,
# serves it over http and installs the packages from it on a clean Debian and a clean Devuan.
set -eu

extra=''
while getopts d: opt; do
	case "${opt}" in
	d) extra="$(CDPATH="" cd -- "${OPTARG}" && pwd)" ;;
	*) exit 2 ;;
	esac
done
shift $((OPTIND - 1))
[ "$#" -gt 0 ] || {
	echo "usage: $0 [-d <dir>] <package>..." >&2
	exit 2
}
cd "$(dirname "$0")/../"

suite="${APT_TEST_SUITE:-dreamweaver}"
server='nginx:1.29-alpine@sha256:5616878291a2eed594aee8db4dade5878cf7edcb475e59193904b198d9b830de'
clients='debian:trixie@sha256:3cda3ca472ce45507a5109c6a3907093e24d9ae67d55954c9a07a45665dafba2
devuan/devuan:excalibur@sha256:a4a7d8a444def6122f92d3bf895b5bab6da065c04efb1c72b91700e8b59fa6f2'
name="apt-test-$$"
work="$(mktemp -d)"
trap 'docker rm -f "${name}" >/dev/null 2>&1 || true
	docker network rm "${name}" >/dev/null 2>&1 || true
	rm -rf "${work}"' EXIT

GNUPGHOME="${work}/gnupg"
export GNUPGHOME
mkdir -m 0700 "${GNUPGHOME}"
gpg --batch --quiet --passphrase '' --quick-generate-key 'trial <trial@invalid>' ed25519 sign 1d
gpg --batch --armor --export >"${work}/trial.asc"

./scripts/fetch.sh "${work}/incoming"
if [ -n "${extra}" ]; then
	mkdir -p "${work}/incoming/${suite}"
	cp "${extra}"/*.deb "${work}/incoming/${suite}/"
fi
APT_PUBLIC_KEY="${work}/trial.asc" ./scripts/apt-repo.sh "${work}/incoming" "${work}/site"
chmod -R a+rX "${work}/site" "${work}/trial.asc"

docker network create "${name}" >/dev/null
docker run -d --name "${name}" --network "${name}" --network-alias apt \
	-v "${work}/site:/usr/share/nginx/html:ro" "${server}" >/dev/null

failed=0
for image in ${clients}; do
	echo "== ${image%@*}"
	if docker run --rm --network "${name}" -e DEBIAN_FRONTEND=noninteractive \
		-v "${work}/trial.asc:/etc/apt/keyrings/h3nc4-trial.asc:ro" "${image}" sh -euc '
			suite="$1"
			shift
			printf "Types: deb\nURIs: http://apt\nSuites: %s\nComponents: main\nSigned-By: /etc/apt/keyrings/h3nc4-trial.asc\n" "${suite}" \
				>/etc/apt/sources.list.d/h3nc4-trial.sources
			apt-get update
			apt-get install -y --no-install-recommends "$@"
			dpkg-query -W "$@"
			! [ -f /etc/apt/sources.list.d/h3nc4-apt.sources ] || cat /etc/apt/sources.list.d/h3nc4-apt.sources
		' sh "${suite}" "$@"; then
		echo "ok ${image%@*}"
	else
		echo "fail ${image%@*}"
		failed=1
	fi
done

docker logs "${name}" 2>/dev/null | grep -c "GET /dists/${suite}/InRelease " |
	sed "s,^,requests for dists/${suite}/InRelease: ,"
exit "${failed}"
